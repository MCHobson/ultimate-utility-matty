import Foundation
import SwiftData
import SwiftUI
import TrackerCore

extension TaskItem {
    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .none }
        set { priorityRaw = newValue.rawValue }
    }

    var isCompleted: Bool { completedAt != nil }

    var sortedSubtasks: [Subtask] {
        (subtasks ?? []).sorted { $0.order < $1.order }
    }

    var snapshot: TaskSnapshot {
        TaskSnapshot(
            id: id,
            title: title,
            priority: priority,
            dueDate: dueDate,
            hasDueTime: hasDueTime,
            completedAt: completedAt,
            createdAt: createdAt,
            categoryID: category?.id,
            goalID: goal?.id,
            milestoneID: milestone?.id,
            recurrence: recurrenceInfo
        )
    }

    /// Check-off from a list. A repeating task logs the current occurrence and
    /// moves to the next one; tapping again the same day undoes that.
    func toggleCompleted(now: Date = Date()) {
        guard isRecurring, completedAt == nil else {
            completedAt = isCompleted ? nil : now
            return
        }
        if let today = completionToday(now: now) {
            undo(today)
        } else {
            completeOccurrence(now: now)
        }
    }
}

// MARK: Repeating tasks

extension TaskItem {
    var isRecurring: Bool { recurrenceFrequencyRaw != nil }

    var recurrenceRule: RecurrenceRule? {
        get {
            guard let raw = recurrenceFrequencyRaw, let frequency = RecurrenceRule.Frequency(rawValue: raw) else { return nil }
            let weekdays = Set(recurrenceWeekdaysRaw.split(separator: ",").compactMap { Int($0) })
            return RecurrenceRule(frequency: frequency, interval: recurrenceInterval, weekdays: weekdays,
                                  dayOfMonth: recurrenceDayOfMonth,
                                  mode: RecurrenceRule.Mode(rawValue: recurrenceModeRaw) ?? .fixed,
                                  endDate: recurrenceEnd)
        }
        set {
            recurrenceFrequencyRaw = newValue?.frequency.rawValue
            recurrenceInterval = newValue?.interval ?? 1
            recurrenceWeekdaysRaw = (newValue?.weekdays.sorted() ?? []).map(String.init).joined(separator: ",")
            recurrenceDayOfMonth = newValue?.dayOfMonth
            recurrenceModeRaw = newValue?.mode.rawValue ?? RecurrenceRule.Mode.fixed.rawValue
            recurrenceEnd = newValue?.endDate
        }
    }

    var recurrenceInfo: RecurrenceInfo? {
        guard let rule = recurrenceRule else { return nil }
        return RecurrenceInfo(
            rule: rule,
            anchor: recurrenceAnchor ?? dueDate ?? createdAt,
            completions: (completions ?? []).map { CompletionSnapshot(id: $0.id, occurrenceDate: $0.occurrenceDate, completedAt: $0.completedAt) },
            pauses: (pauses ?? []).map { PauseSnapshot(id: $0.id, start: $0.start, end: $0.end) }
        )
    }

    var sortedCompletions: [TaskCompletion] {
        (completions ?? []).sorted { $0.completedAt > $1.completedAt }
    }

    var activePause: PausePeriod? {
        (pauses ?? []).first { $0.end == nil }
    }

    func completionToday(now: Date = Date(), calendar: Calendar = .current) -> TaskCompletion? {
        sortedCompletions.first { calendar.isDate($0.completedAt, inSameDayAs: now) }
    }

    func habitStatus(thresholds: HabitThresholds, now: Date = Date()) -> HabitStatus? {
        guard let info = recurrenceInfo, completedAt == nil else { return nil }
        return HabitEngine.status(info, hasDueTime: hasDueTime, thresholds: thresholds, context: DateContext(calendar: .current, now: now))
    }

    /// Logs the occurrence the task stands for and rolls the due date forward.
    func completeOccurrence(now: Date = Date(), calendar: Calendar = .current) {
        guard let rule = recurrenceRule, let context = modelContext else { return }
        let anchor = recurrenceAnchor ?? dueDate ?? now
        let occurrence = dueDate ?? anchor
        let completion = TaskCompletion(occurrenceDate: occurrence, completedAt: now)
        context.insert(completion)
        completion.task = self

        let next: Date? = switch rule.mode {
        case .fixed: rule.nextOccurrence(after: occurrence, anchor: anchor, calendar: calendar)
        case .afterCompletion: rule.dueAfterCompletion(at: now, anchor: anchor, calendar: calendar)
        }
        if let next {
            dueDate = next
        } else {
            completedAt = now // the schedule has ended
        }
    }

    /// Takes a completion back; the task returns to that occurrence.
    func undo(_ completion: TaskCompletion) {
        dueDate = completion.occurrenceDate
        completedAt = nil
        modelContext?.delete(completion)
    }

    func togglePause(now: Date = Date()) {
        if let pause = activePause {
            pause.end = now
        } else if let context = modelContext {
            let pause = PausePeriod(start: now)
            context.insert(pause)
            pause.task = self
        }
    }
}

/// Moves fixed-schedule tasks past occurrences that were missed, so each task
/// always shows the occurrence that's open now. Run on launch and when the app
/// comes back to the foreground.
enum RecurrenceSync {
    @MainActor
    static func catchUp(in context: ModelContext, now: Date = Date()) {
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.recurrenceFrequencyRaw != nil && $0.completedAt == nil })
        guard let tasks = try? context.fetch(descriptor) else { return }
        let dateContext = DateContext(calendar: .current, now: now)
        for task in tasks {
            guard let info = task.recurrenceInfo, info.rule.mode == .fixed else { continue }
            if let current = RecurrenceEngine.currentOccurrence(info, hasDueTime: task.hasDueTime, context: dateContext) {
                if task.dueDate != current { task.dueDate = current }
            } else {
                task.completedAt = info.completions.map(\.completedAt).max() ?? now
            }
        }
    }
}

extension TaskCategory {
    var paletteColor: CategoryColor { CategoryPalette.color(forKey: colorKey) }
    var color: Color { paletteColor.color }
}

extension CategoryColor {
    /// The palette color, switching between its light and dark variants.
    var color: Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? self.darkHex : self.lightHex)
        })
    }
}

extension UIColor {
    convenience init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt32(digits, radix: 16) ?? 0x808080
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}
