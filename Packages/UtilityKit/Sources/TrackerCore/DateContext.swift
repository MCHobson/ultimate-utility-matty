import Foundation

/// The calendar and "now" that every date calculation runs against.
/// Engines take this instead of calling Date() so tests are deterministic and
/// time-zone edge cases can be tested.
public struct DateContext: Sendable {
    public var calendar: Calendar
    public var now: Date

    public init(calendar: Calendar, now: Date) {
        self.calendar = calendar
        self.now = now
    }

    public static var current: DateContext {
        DateContext(calendar: trackerCalendar, now: Date())
    }

    /// Settings key for the first day of the week (`Calendar` weekday,
    /// 1 = Sunday, 2 = Monday). Monday unless the user picks another day.
    public static let firstWeekdayKey = "tracker.firstWeekday"

    /// The device calendar, with the week starting on the user's chosen day.
    /// Weekly rounds ("3 times a week") and "this week" totals use it.
    public static var trackerCalendar: Calendar {
        var calendar = Calendar.current
        let stored = UserDefaults.standard.integer(forKey: firstWeekdayKey)
        calendar.firstWeekday = (1...7).contains(stored) ? stored : 2
        return calendar
    }

    public var startOfToday: Date { calendar.startOfDay(for: now) }

    public func isToday(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: now)
    }
}
