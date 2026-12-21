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
        DateContext(calendar: .current, now: Date())
    }

    public var startOfToday: Date { calendar.startOfDay(for: now) }

    public func isToday(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: now)
    }
}
