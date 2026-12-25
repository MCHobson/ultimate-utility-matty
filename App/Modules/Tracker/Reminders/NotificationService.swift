import SwiftData
import TrackerCore
import UserNotifications

/// Schedules what `NotificationPlanner` decides, and handles the buttons on a
/// delivered reminder (Complete, In 1 hour, Stop timer). Local only.
@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    enum Category {
        static let task = "task"
        static let timer = "timer"
    }

    enum Action {
        static let complete = "complete"
        static let snooze = "snooze"
        static let stopTimer = "stopTimer"
    }

    private var container: ModelContainer?
    /// Off for demo and test stores, so they never touch real reminders.
    private var isEnabled = false
    private var pendingRefresh: Task<Void, Never>?
    private var center: UNUserNotificationCenter { .current() }

    func configure(container: ModelContainer, enabled: Bool) {
        self.container = container
        isEnabled = enabled
        guard enabled else { return }
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Category.task, actions: [
                UNNotificationAction(identifier: Action.complete, title: "Complete"),
                UNNotificationAction(identifier: Action.snooze, title: "Remind me in 1 hour"),
            ], intentIdentifiers: []),
            UNNotificationCategory(identifier: Category.timer, actions: [
                UNNotificationAction(identifier: Action.stopTimer, title: "Stop timer", options: [.destructive]),
            ], intentIdentifiers: []),
        ])
    }

    /// Asks once, the first time a reminder is set.
    func requestPermission() {
        guard isEnabled else { return }
        NotificationCenterCalls.requestAuthorization {
            Task { @MainActor in NotificationService.shared.refresh() }
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await NotificationCenterCalls.authorizationStatus()
    }

    private func pendingIdentifiers() async -> [String] {
        await NotificationCenterCalls.pendingIdentifiers()
    }

    /// Re-plans shortly (several saves in a row cause one refresh).
    func refresh() {
        guard isEnabled else { return }
        pendingRefresh?.cancel()
        pendingRefresh = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await replan()
        }
    }

    private func replan() async {
        guard let context = container?.mainContext else { return }
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(
            predicate: #Predicate { $0.reminderOffsetMinutes != nil && $0.completedAt == nil }))) ?? []
        let running = TimerActions.runningEntries(in: context).first.map {
            NotificationPlanner.RunningTimer(entry: $0.snapshot, title: $0.targetTitle)
        }
        let planned = NotificationPlanner.plan(
            tasks: tasks.map(\.snapshot),
            runningTimer: running,
            settings: ReminderSettingsStore.settings,
            context: .current)

        let pending = await pendingIdentifiers()
        // Planned ones are replaced; a snooze goes once its task is done or
        // its reminder is turned off.
        let open = Set(tasks.map { "snooze.\($0.id.uuidString)" })
        let stale = pending.filter {
            $0.hasPrefix(NotificationPlanner.idPrefix) || ($0.hasPrefix("snooze.") && !open.contains($0))
        }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        for item in planned {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            switch item.kind {
            case .task(let id):
                content.categoryIdentifier = Category.task
                content.userInfo = ["taskID": id.uuidString]
                content.threadIdentifier = id.uuidString
            case .timer(let entryID):
                content.categoryIdentifier = Category.timer
                content.userInfo = ["entryID": entryID.uuidString]
            }
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger), withCompletionHandler: nil)
        }
    }

    // MARK: Delivered reminders

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let action = response.actionIdentifier
        let info = response.notification.request.content.userInfo
        let taskID = (info["taskID"] as? String).flatMap(UUID.init(uuidString:))
        let entryID = (info["entryID"] as? String).flatMap(UUID.init(uuidString:))
        let content = response.notification.request.content
        let title = content.title
        let body = content.body
        await handle(action: action, taskID: taskID, entryID: entryID, title: title, body: body)
    }

    private func handle(action: String, taskID: UUID?, entryID: UUID?, title: String, body: String) async {
        guard let context = container?.mainContext else { return }
        switch action {
        case Action.complete:
            guard let taskID,
                  let task = try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == taskID })).first
            else { return }
            // Never undo: only complete if it isn't already done (for today).
            let alreadyDone = task.isRecurring ? task.completionToday() != nil : task.completedAt != nil
            if !alreadyDone { task.toggleCompleted() }
        case Action.snooze:
            guard let taskID else { return }
            let snoozeContent = UNMutableNotificationContent()
            snoozeContent.title = title
            snoozeContent.body = body
            snoozeContent.sound = .default
            snoozeContent.categoryIdentifier = Category.task
            snoozeContent.userInfo = ["taskID": taskID.uuidString]
            snoozeContent.threadIdentifier = taskID.uuidString
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
            center.add(UNNotificationRequest(identifier: "snooze.\(taskID.uuidString)",
                                             content: snoozeContent, trigger: trigger), withCompletionHandler: nil)
        case Action.stopTimer:
            guard let entryID else { return }
            for entry in TimerActions.runningEntries(in: context) where entry.id == entryID {
                TimerActions.stop(entry)
            }
        default:
            return
        }
        try? context.save()
        refresh()
    }
}

/// iOS calls these completion handlers on a background thread. A closure
/// written inside the main-actor service would be treated as main-actor code,
/// and Swift 6 stops the app when such code runs off the main thread (the
/// launch crash of 2026-12-25). Written here, outside any actor, the closures
/// can run on any thread.
enum NotificationCenterCalls {
    nonisolated static func requestAuthorization(then done: @escaping @Sendable () -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            done()
        }
    }

    nonisolated static func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    /// Identifiers only: the requests themselves aren't Sendable.
    nonisolated static func pendingIdentifiers() async -> [String] {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                continuation.resume(returning: requests.map(\.identifier))
            }
        }
    }
}
