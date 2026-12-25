import Foundation

/// "Last 7 days" or "Last 30 days", compared with the same length just before.
public enum InsightsRange: Int, CaseIterable, Hashable, Sendable {
    case week = 7
    case month = 30

    public var title: String { self == .week ? "7 days" : "30 days" }
}

/// A number for the chosen range and the one before it ("12, up 3").
public struct InsightsMetric<Value: Hashable & Sendable>: Hashable, Sendable {
    public var current: Value
    public var previous: Value
}

public struct DayStat: Hashable, Sendable, Identifiable {
    public var day: Date
    public var completed: Int
    public var focusSeconds: TimeInterval
    public var id: Date { day }
}

public struct InsightsReport: Hashable, Sendable {
    public var range: InsightsRange
    public var interval: DateInterval
    /// Tasks checked off, counting each completion of a repeating task.
    public var completed: InsightsMetric<Int>
    /// Share of completions with a due date that were done by then (nil: none).
    public var onTime: InsightsMetric<Double?>
    public var focusSeconds: InsightsMetric<TimeInterval>
    /// Habit-eligible repeating tasks: done ÷ (done + missed) for occurrences
    /// that opened in the range (nil: none settled).
    public var habitConsistency: InsightsMetric<Double?>
    /// Open tasks past due right now.
    public var overdueNow: Int
    public var days: [DayStat]
    /// Where the time went, most first (at most 5).
    public var topTime: [TimeShare]
}

public struct TimeShare: Hashable, Sendable {
    public var target: TimeTarget
    public var seconds: TimeInterval
}

/// Performance analytics for the Insights tab (PLAN.md Phase 5). Everything is
/// derived from logs; nothing is stored.
public enum InsightsEngine {
    struct Completion {
        var at: Date
        /// When it was due, if it was.
        var due: Date?
        var hasDueTime: Bool
    }

    public static func report(
        tasks: [TaskSnapshot],
        timeEntries: [TimeEntrySnapshot],
        range: InsightsRange,
        context: DateContext
    ) -> InsightsReport {
        let calendar = context.calendar
        let end = calendar.date(byAdding: .day, value: 1, to: context.startOfToday) ?? context.now
        let start = calendar.date(byAdding: .day, value: -range.rawValue, to: end) ?? end
        let previousStart = calendar.date(byAdding: .day, value: -range.rawValue, to: start) ?? start
        let current = DateInterval(start: start, end: end)
        let previous = DateInterval(start: previousStart, end: start)

        let completions = tasks.flatMap(completions(of:))
        func inRange(_ interval: DateInterval) -> [Completion] {
            completions.filter { $0.at >= interval.start && $0.at < interval.end }
        }

        let habit = habitCounts(tasks: tasks, context: context)

        var days: [DayStat] = []
        var day = start
        while day < end {
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? end
            let interval = DateInterval(start: day, end: next)
            days.append(DayStat(
                day: day,
                completed: inRange(interval).count,
                focusSeconds: TimeTotals.within(interval, timeEntries, now: context.now)))
            day = next
        }

        var byTarget: [TimeTarget: TimeInterval] = [:]
        for entry in timeEntries {
            guard let target = entry.target else { continue }
            byTarget[target, default: 0] += entry.seconds(in: current, now: context.now)
        }
        let topTime = byTarget.filter { $0.value >= 60 }
            .map { TimeShare(target: $0.key, seconds: $0.value) }
            .sorted { $0.seconds > $1.seconds }
            .prefix(5)

        return InsightsReport(
            range: range,
            interval: current,
            completed: InsightsMetric(current: inRange(current).count, previous: inRange(previous).count),
            onTime: InsightsMetric(current: onTimeRate(inRange(current), calendar: calendar),
                                   previous: onTimeRate(inRange(previous), calendar: calendar)),
            focusSeconds: InsightsMetric(current: TimeTotals.within(current, timeEntries, now: context.now),
                                         previous: TimeTotals.within(previous, timeEntries, now: context.now)),
            habitConsistency: InsightsMetric(current: habit(current), previous: habit(previous)),
            overdueNow: tasks.filter { $0.dueStatus(in: context).isOverdue }.count,
            days: days,
            topTime: Array(topTime))
    }

    static func completions(of task: TaskSnapshot) -> [Completion] {
        if let recurrence = task.recurrence {
            // A finished schedule also sets completedAt; its last occurrence is
            // already in the log, so it isn't counted twice.
            return recurrence.completions.map {
                Completion(at: $0.completedAt, due: $0.occurrenceDate, hasDueTime: task.hasDueTime)
            }
        }
        guard let completedAt = task.completedAt else { return [] }
        return [Completion(at: completedAt, due: task.dueDate, hasDueTime: task.hasDueTime)]
    }

    static func onTimeRate(_ completions: [Completion], calendar: Calendar) -> Double? {
        let due = completions.filter { $0.due != nil }
        guard !due.isEmpty else { return nil }
        let onTime = due.filter { completion in
            guard let date = completion.due else { return false }
            if completion.hasDueTime { return completion.at <= date }
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
            return completion.at < endOfDay
        }
        return Double(onTime.count) / Double(due.count)
    }

    /// Settled habit outcomes, as a function of the interval they opened in.
    static func habitCounts(tasks: [TaskSnapshot], context: DateContext) -> (DateInterval) -> Double? {
        let records = tasks.compactMap { task -> [OccurrenceRecord]? in
            guard let info = task.recurrence, task.completedAt == nil else { return nil }
            return HabitEngine.outcomes(info, hasDueTime: task.hasDueTime, context: context)
        }.flatMap { $0 }
        return { interval in
            let settled = records.filter { interval.contains($0.date) && ($0.outcome == .done || $0.outcome == .missed) }
            guard !settled.isEmpty else { return nil }
            return Double(settled.filter { $0.outcome == .done }.count) / Double(settled.count)
        }
    }
}

public enum InsightsText {
    /// "+3", "−2", "Same" against the previous range.
    public static func delta(_ current: Int, _ previous: Int) -> String {
        let change = current - previous
        return change == 0 ? "Same" : change > 0 ? "+\(change)" : "−\(-change)"
    }

    /// Percentage-point change: "+12 pts".
    public static func delta(_ current: Double?, _ previous: Double?) -> String? {
        guard let current, let previous else { return nil }
        let points = Int((current * 100).rounded()) - Int((previous * 100).rounded())
        return points == 0 ? "Same" : points > 0 ? "+\(points) pts" : "−\(-points) pts"
    }

    public static func delta(seconds current: TimeInterval, _ previous: TimeInterval) -> String {
        let change = current - previous
        if abs(change) < 60 { return "Same" }
        return (change > 0 ? "+" : "−") + DurationText.short(abs(change))
    }

    public static func percent(_ value: Double?) -> String {
        value.map { "\(Int(($0 * 100).rounded()))%" } ?? "–"
    }
}
