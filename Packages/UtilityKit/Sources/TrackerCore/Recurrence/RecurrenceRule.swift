import Foundation

/// How a task repeats (PLAN.md §3 design notes). One rule per task; completing
/// the task logs a completion and rolls the due date forward. No copies are made.
public struct RecurrenceRule: Codable, Hashable, Sendable {
    public enum Frequency: String, Codable, CaseIterable, Sendable {
        case daily, weekly, monthly
    }

    public enum Mode: String, Codable, CaseIterable, Sendable {
        /// "Every Monday": occurrences are fixed in the calendar and can be missed.
        case fixed
        /// "3 days after done": the next due date counts from the completion.
        case afterCompletion
    }

    public var frequency: Frequency
    /// Every `interval` days / weeks / months. At least 1.
    public var interval: Int
    /// Weekly only: `Calendar` weekdays (1 = Sunday … 7 = Saturday).
    /// Empty means the anchor's weekday.
    public var weekdays: Set<Int>
    /// Monthly only: day of the month, clamped to the month's length
    /// (31 → Feb 28). nil means the anchor's day.
    public var dayOfMonth: Int?
    public var mode: Mode
    /// No occurrences after this day.
    public var endDate: Date?

    public init(
        frequency: Frequency,
        interval: Int = 1,
        weekdays: Set<Int> = [],
        dayOfMonth: Int? = nil,
        mode: Mode = .fixed,
        endDate: Date? = nil
    ) {
        self.frequency = frequency
        self.interval = max(1, interval)
        self.weekdays = weekdays.filter { (1...7).contains($0) }
        self.dayOfMonth = dayOfMonth.map { min(max($0, 1), 31) }
        self.mode = mode
        self.endDate = endDate
    }

    /// Only fixed-schedule tasks can be missed, so only they can earn a habit badge.
    public var isHabitEligible: Bool { mode == .fixed }
}

extension RecurrenceRule {
    /// Occurrences of a fixed schedule starting at `anchor` (the first due date),
    /// in order, up to and including `through`. Each keeps the anchor's time of day.
    public func occurrences(anchor: Date, through: Date, calendar: Calendar, limit: Int = 10_000) -> [Date] {
        var result: [Date] = []
        forEachOccurrence(anchor: anchor, calendar: calendar) { date in
            guard date <= through, result.count < limit else { return false }
            result.append(date)
            return true
        }
        return result
    }

    /// The first occurrence strictly after `date`, or nil when the rule has ended.
    public func nextOccurrence(after date: Date, anchor: Date, calendar: Calendar) -> Date? {
        var found: Date?
        var steps = 0
        forEachOccurrence(anchor: anchor, calendar: calendar) { occurrence in
            steps += 1
            if occurrence > date { found = occurrence; return false }
            return steps < 100_000
        }
        return found
    }

    /// After-completion mode: the due date that follows a completion.
    public func dueAfterCompletion(at completedAt: Date, anchor: Date, calendar: Calendar) -> Date? {
        let day = calendar.startOfDay(for: completedAt)
        let component: Calendar.Component = switch frequency {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
        guard let nextDay = calendar.date(byAdding: component, value: interval, to: day) else { return nil }
        let next = withTime(of: anchor, on: nextDay, calendar: calendar)
        return isWithinEnd(next, calendar: calendar) ? next : nil
    }

    // MARK: Generation

    /// Calls `body` with each occurrence in order until it returns false or the
    /// rule ends.
    func forEachOccurrence(anchor: Date, calendar: Calendar, _ body: (Date) -> Bool) {
        switch frequency {
        case .daily:
            var index = 0
            while let date = calendar.date(byAdding: .day, value: index * interval, to: anchor) {
                guard isWithinEnd(date, calendar: calendar), body(date) else { return }
                index += 1
            }

        case .weekly:
            let anchorWeekday = calendar.component(.weekday, from: anchor)
            let days = (weekdays.isEmpty ? [anchorWeekday] : weekdays).sorted {
                offset(of: $0, calendar: calendar) < offset(of: $1, calendar: calendar)
            }
            guard let firstWeek = calendar.dateInterval(of: .weekOfYear, for: anchor)?.start else { return }
            var week = 0
            while let weekStart = calendar.date(byAdding: .weekOfYear, value: week * interval, to: firstWeek) {
                for weekday in days {
                    guard let day = calendar.date(byAdding: .day, value: offset(of: weekday, calendar: calendar), to: weekStart)
                    else { continue }
                    let date = withTime(of: anchor, on: day, calendar: calendar)
                    if date < anchor { continue }
                    guard isWithinEnd(date, calendar: calendar), body(date) else { return }
                }
                week += 1
            }

        case .monthly:
            let anchorDay = calendar.component(.day, from: anchor)
            let wantedDay = dayOfMonth ?? anchorDay
            guard let firstMonth = calendar.dateInterval(of: .month, for: anchor)?.start else { return }
            var month = 0
            while let monthStart = calendar.date(byAdding: .month, value: month * interval, to: firstMonth) {
                let length = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 28
                if let day = calendar.date(byAdding: .day, value: min(wantedDay, length) - 1, to: monthStart) {
                    let date = withTime(of: anchor, on: day, calendar: calendar)
                    if date >= anchor {
                        guard isWithinEnd(date, calendar: calendar), body(date) else { return }
                    }
                }
                month += 1
            }
        }
    }

    /// Days from the start of the week to `weekday`.
    private func offset(of weekday: Int, calendar: Calendar) -> Int {
        (weekday - calendar.firstWeekday + 7) % 7
    }

    private func isWithinEnd(_ date: Date, calendar: Calendar) -> Bool {
        guard let endDate else { return true }
        return calendar.startOfDay(for: date) <= calendar.startOfDay(for: endDate)
    }

    private func withTime(of anchor: Date, on day: Date, calendar: Calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: anchor)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0,
                             of: calendar.startOfDay(for: day)) ?? day
    }
}

extension RecurrenceRule {
    /// "Every day", "Every 2 weeks on Mon, Wed", "Monthly on day 15",
    /// "3 days after done".
    public func summary(calendar: Calendar, anchor: Date? = nil) -> String {
        let unit: String = switch frequency {
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
        }
        let plural = interval == 1 ? unit : "\(interval) \(unit)s"
        if mode == .afterCompletion {
            return "\(interval == 1 ? "1 \(unit)" : plural) after done"
        }
        var text = interval == 1 ? (frequency == .daily ? "Every day" : "Every \(unit)") : "Every \(plural)"
        switch frequency {
        case .daily:
            break
        case .weekly:
            let days = weekdays.isEmpty ? anchor.map { [calendar.component(.weekday, from: $0)] } ?? [] : Array(weekdays)
            if !days.isEmpty {
                let symbols = calendar.shortWeekdaySymbols
                let ordered = days.sorted { (($0 - calendar.firstWeekday + 7) % 7) < (($1 - calendar.firstWeekday + 7) % 7) }
                text += " on " + ordered.map { symbols[$0 - 1] }.joined(separator: ", ")
            }
        case .monthly:
            if let day = dayOfMonth ?? anchor.map({ calendar.component(.day, from: $0) }) {
                text += " on day \(day)"
            }
        }
        return text
    }
}
