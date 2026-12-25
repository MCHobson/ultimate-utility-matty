import Foundation

/// Reminder choices offered in the task editor, in minutes before the due
/// moment. Timed tasks get minutes and hours; all-day tasks get "on the day"
/// and "the day before", both at the default reminder time.
public enum ReminderChoice {
    public static let timed: [Int] = [0, 10, 30, 60, 1_440]
    public static let allDay: [Int] = [0, 1_440]

    public static func title(_ minutes: Int, hasDueTime: Bool) -> String {
        if !hasDueTime { return minutes >= 1_440 ? "The day before" : "On the day" }
        switch minutes {
        case 0: return "At the time"
        case 1_440: return "1 day before"
        case let m where m % 60 == 0: return m == 60 ? "1 hour before" : "\(m / 60) hours before"
        default: return "\(minutes) minutes before"
        }
    }
}

/// When to send reminders that don't come from a task.
public struct ReminderSettings: Hashable, Sendable {
    /// All-day tasks remind at this time (default 9:00).
    public var allDayHour: Int
    public var allDayMinute: Int
    /// Ask whether a timer is still running after `TimerRules.forgottenAfter`.
    public var timerCheck: Bool

    public init(allDayHour: Int = 9, allDayMinute: Int = 0, timerCheck: Bool = true) {
        self.allDayHour = allDayHour
        self.allDayMinute = allDayMinute
        self.timerCheck = timerCheck
    }
}

public struct PlannedNotification: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case task(UUID)
        case timer(entryID: UUID)
    }

    /// Stable, so re-planning replaces rather than duplicates. Always starts
    /// with `NotificationPlanner.idPrefix`.
    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String
    public var kind: Kind
}

/// Decides WHAT to schedule (PLAN.md §3: a rolling window under iOS's limit of
/// 64 pending). The app removes its pending planned requests and adds these.
public enum NotificationPlanner {
    public static let idPrefix = "plan."
    /// Room is left under iOS's 64 for snoozed reminders.
    public static let defaultLimit = 60
    /// Repeating tasks: how many upcoming occurrences each, and how far ahead.
    public static let occurrencesPerTask = 8
    public static let horizonDays = 35

    public struct RunningTimer: Sendable {
        public var entry: TimeEntrySnapshot
        public var title: String
        public init(entry: TimeEntrySnapshot, title: String) {
            self.entry = entry
            self.title = title
        }
    }

    public static func plan(
        tasks: [TaskSnapshot],
        runningTimer: RunningTimer?,
        settings: ReminderSettings,
        context: DateContext,
        limit: Int = defaultLimit
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []
        for task in tasks {
            planned += plan(task: task, settings: settings, context: context)
        }
        planned.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }

        var result: [PlannedNotification] = []
        if settings.timerCheck, let runningTimer, runningTimer.entry.end == nil {
            let fire = runningTimer.entry.start.addingTimeInterval(TimerRules.forgottenAfter)
            if fire > context.now {
                result.append(PlannedNotification(
                    id: "\(idPrefix)timer.\(runningTimer.entry.id.uuidString)",
                    fireDate: fire,
                    title: "Is the timer still running?",
                    body: "\(runningTimer.title) has been timing for \(DurationText.short(TimerRules.forgottenAfter)).",
                    kind: .timer(entryID: runningTimer.entry.id)))
            }
        }
        result += planned.prefix(max(0, limit - result.count))
        return result
    }

    static func plan(task: TaskSnapshot, settings: ReminderSettings, context: DateContext) -> [PlannedNotification] {
        guard let offset = task.reminderOffsetMinutes, let dueDate = task.dueDate, !task.isCompleted else { return [] }
        let calendar = context.calendar

        var dueDates = [dueDate]
        if let info = task.recurrence {
            if info.isPaused(at: context.now) { return [] }
            if info.rule.mode == .fixed,
               let horizon = calendar.date(byAdding: .day, value: horizonDays, to: context.now) {
                let firstDay = calendar.startOfDay(for: dueDate)
                let done = Set(info.completions.map { calendar.startOfDay(for: $0.occurrenceDate) })
                dueDates = info.rule.occurrences(anchor: info.anchor, through: horizon, calendar: calendar)
                    .filter { $0 >= firstDay && !done.contains(calendar.startOfDay(for: $0)) }
                    .filter { date in !info.pauses.contains { $0.contains(date) } }
                    .prefix(occurrencesPerTask)
                    .map { $0 }
            }
        }

        return dueDates.compactMap { due in
            let moment = task.hasDueTime
                ? due
                : calendar.date(bySettingHour: settings.allDayHour, minute: settings.allDayMinute, second: 0,
                                of: calendar.startOfDay(for: due)) ?? due
            let fire = moment.addingTimeInterval(TimeInterval(-offset * 60))
            guard fire > context.now else { return nil }
            return PlannedNotification(
                id: "\(idPrefix)task.\(task.id.uuidString).\(Int(due.timeIntervalSince1970))",
                fireDate: fire,
                title: task.title,
                body: body(offset: offset, hasDueTime: task.hasDueTime, due: due, calendar: calendar),
                kind: .task(task.id))
        }
    }

    static func body(offset: Int, hasDueTime: Bool, due: Date, calendar: Calendar) -> String {
        if !hasDueTime { return offset >= 1_440 ? "Due tomorrow" : "Due today" }
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current, calendar: calendar)
        style.timeZone = calendar.timeZone
        let time = due.formatted(style)
        switch offset {
        case 0: return "Due now"
        case 1_440...: return "Due tomorrow at \(time)"
        default: return "Due at \(time)"
        }
    }
}
