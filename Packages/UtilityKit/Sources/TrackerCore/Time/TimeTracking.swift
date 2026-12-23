import Foundation

/// What a timer or time entry is logged against.
public enum TimeTarget: Hashable, Sendable {
    case task(UUID)
    case goal(UUID)
}

/// Rules for the start/stop timer. A running timer is a time entry with no end.
public enum TimerRules {
    /// A timer left running this long is probably forgotten (PLAN.md: 3 hours).
    public static let forgottenAfter: TimeInterval = 3 * 3600

    /// The running timer, if any. With bad data (several running, e.g. from
    /// two devices syncing), the most recently started one wins.
    public static func running(in entries: [TimeEntrySnapshot]) -> TimeEntrySnapshot? {
        entries.filter { $0.end == nil }.max { $0.start < $1.start }
    }

    /// Entries to stop before starting a new timer: only one runs at a time.
    public static func entriesToStop(beforeStarting target: TimeTarget, in entries: [TimeEntrySnapshot]) -> [UUID] {
        entries.filter { $0.end == nil }.map(\.id)
    }

    public static func isRunning(_ target: TimeTarget, in entries: [TimeEntrySnapshot]) -> Bool {
        entries.contains { $0.end == nil && $0.target == target }
    }

    public static func looksForgotten(_ entry: TimeEntrySnapshot, now: Date) -> Bool {
        entry.end == nil && now.timeIntervalSince(entry.start) >= forgottenAfter
    }

    /// Checks a manual entry. Returns nil when it's fine.
    public static func problem(start: Date, end: Date, now: Date) -> ManualEntryProblem? {
        if end <= start { return .endsBeforeStart }
        if end > now.addingTimeInterval(60) { return .inFuture }
        if end.timeIntervalSince(start) > 24 * 3600 { return .longerThanADay }
        return nil
    }
}

public enum ManualEntryProblem: Equatable, Sendable {
    case endsBeforeStart, inFuture, longerThanADay

    public var message: String {
        switch self {
        case .endsBeforeStart: "The end must be after the start."
        case .inFuture: "The end can't be in the future."
        case .longerThanADay: "An entry can't be longer than 24 hours."
        }
    }
}

extension TimeEntrySnapshot {
    public var target: TimeTarget? {
        if let taskID { return .task(taskID) }
        if let goalID { return .goal(goalID) }
        return nil
    }

    /// Seconds of this entry that fall inside `interval`, counting a running
    /// entry up to `now`.
    public func seconds(in interval: DateInterval, now: Date) -> TimeInterval {
        let end = self.end ?? now
        guard end > start else { return 0 }
        let overlapStart = max(start, interval.start)
        let overlapEnd = min(end, interval.end)
        return max(0, overlapEnd.timeIntervalSince(overlapStart))
    }
}

/// Totals over time entries.
public enum TimeTotals {
    public static func total(_ entries: [TimeEntrySnapshot], now: Date) -> TimeInterval {
        entries.reduce(0) { $0 + $1.duration(now: now) }
    }

    public static func total(for target: TimeTarget, in entries: [TimeEntrySnapshot], now: Date) -> TimeInterval {
        total(entries.filter { $0.target == target }, now: now)
    }

    /// Time logged today; entries crossing midnight count only their part in today.
    public static func today(_ entries: [TimeEntrySnapshot], context: DateContext) -> TimeInterval {
        let start = context.startOfToday
        let end = context.calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return within(DateInterval(start: start, end: end), entries, now: context.now)
    }

    /// Time logged in the current week (the calendar's first weekday).
    public static func thisWeek(_ entries: [TimeEntrySnapshot], context: DateContext) -> TimeInterval {
        guard let week = context.calendar.dateInterval(of: .weekOfYear, for: context.now) else { return 0 }
        return within(week, entries, now: context.now)
    }

    public static func within(_ interval: DateInterval, _ entries: [TimeEntrySnapshot], now: Date) -> TimeInterval {
        entries.reduce(0) { $0 + $1.seconds(in: interval, now: now) }
    }
}

/// How durations read in the app.
public enum DurationText {
    /// "1h 20m", "45m", "<1m", "0m"
    public static func short(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        if total <= 0 { return "0m" }
        if total < 60 { return "<1m" }
        let hours = total / 3600, minutes = (total % 3600) / 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }

    /// A running clock: "4:05", "1:02:03".
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}
