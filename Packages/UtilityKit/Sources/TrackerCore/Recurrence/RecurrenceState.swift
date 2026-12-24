import Foundation

/// One logged completion of a recurring task.
public struct CompletionSnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// The due date of the occurrence this completion satisfies.
    public var occurrenceDate: Date
    public var completedAt: Date

    public init(id: UUID = UUID(), occurrenceDate: Date, completedAt: Date) {
        self.id = id
        self.occurrenceDate = occurrenceDate
        self.completedAt = completedAt
    }
}

/// A pause (vacation, sickness). `end == nil` while still paused.
public struct PauseSnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var start: Date
    public var end: Date?

    public init(id: UUID = UUID(), start: Date, end: Date? = nil) {
        self.id = id
        self.start = start
        self.end = end
    }

    public func contains(_ date: Date) -> Bool {
        date >= start && (end.map { date < $0 } ?? true)
    }
}

/// Everything about a task's repetition.
public struct RecurrenceInfo: Hashable, Sendable {
    public var rule: RecurrenceRule
    /// The first due date; fixed schedules count from here.
    public var anchor: Date
    public var completions: [CompletionSnapshot]
    public var pauses: [PauseSnapshot]

    public init(rule: RecurrenceRule, anchor: Date, completions: [CompletionSnapshot] = [], pauses: [PauseSnapshot] = []) {
        self.rule = rule
        self.anchor = anchor
        self.completions = completions
        self.pauses = pauses
    }

    public func isPaused(at date: Date) -> Bool {
        pauses.contains { $0.contains(date) }
    }
}

/// Moves a recurring task's due date.
public enum RecurrenceEngine {
    /// When an occurrence "comes due": an all-day one at the start of its day,
    /// a timed one at its time. The previous occurrence is missed once the next
    /// one has come due (habit rule a).
    public static func comesDue(_ occurrence: Date, hasDueTime: Bool, calendar: Calendar) -> Date {
        hasDueTime ? occurrence : calendar.startOfDay(for: occurrence)
    }

    static func isCompleted(_ occurrence: Date, in completions: [CompletionSnapshot], calendar: Calendar) -> Bool {
        completions.contains { calendar.isDate($0.occurrenceDate, inSameDayAs: occurrence) }
    }

    /// The occurrence the task stands for right now: the latest one that has
    /// come due, unless it's already done, in which case the next one. Missed
    /// occurrences are skipped, so an overdue task moves on when the next one
    /// comes due. Returns nil when the schedule has ended and everything is done.
    public static func currentOccurrence(_ info: RecurrenceInfo, hasDueTime: Bool, context: DateContext) -> Date? {
        let calendar = context.calendar
        switch info.rule.mode {
        case .fixed:
            var latestDue: Date?
            var firstUpcoming: Date?
            info.rule.forEachOccurrence(anchor: info.anchor, calendar: calendar) { occurrence in
                if comesDue(occurrence, hasDueTime: hasDueTime, calendar: calendar) <= context.now {
                    latestDue = occurrence
                    return true
                }
                firstUpcoming = occurrence
                return false
            }
            if let latestDue, !isCompleted(latestDue, in: info.completions, calendar: calendar) {
                return latestDue
            }
            return firstUpcoming

        case .afterCompletion:
            guard let last = info.completions.max(by: { $0.completedAt < $1.completedAt }) else { return info.anchor }
            return info.rule.dueAfterCompletion(at: last.completedAt, anchor: info.anchor, calendar: calendar)

        case .timesPerPeriod:
            // Due by the last day of this round; once the round is done, by the
            // last day of the next one.
            guard let progress = periodProgress(info, context: context) else { return nil }
            let round = progress.isDone
                ? info.rule.period(containing: progress.period.end, calendar: calendar)
                : progress.period
            guard let round else { return nil }
            if let end = info.rule.endDate, round.start > calendar.startOfDay(for: end) { return nil }
            let lastDay = calendar.date(byAdding: .day, value: -1, to: round.end) ?? round.start
            let time = calendar.dateComponents([.hour, .minute], from: info.anchor)
            return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: lastDay)
        }
    }

    /// `.timesPerPeriod`: completions so far in the round containing now (or the
    /// first round, if the task starts later).
    public static func periodProgress(_ info: RecurrenceInfo, context: DateContext) -> PeriodProgress? {
        guard info.rule.mode == .timesPerPeriod else { return nil }
        let calendar = context.calendar
        let date = max(context.now, info.anchor)
        guard let period = info.rule.period(containing: date, calendar: calendar) else { return nil }
        let count = info.completions.filter { period.contains($0.completedAt) }.count
        return PeriodProgress(period: period, done: count, target: info.rule.timesPerPeriod)
    }
}

/// "1 of 3 this week".
public struct PeriodProgress: Hashable, Sendable {
    public var period: DateInterval
    public var done: Int
    public var target: Int
    public var isDone: Bool { done >= target }
}
