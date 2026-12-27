import Foundation

/// Short due-date text for a task row, e.g. "Overdue 2d", "Today 5:00 PM",
/// "Tomorrow", "Fri", "Jan 14".
public struct DueLabel: Equatable, Sendable {
    public enum Tone: Sendable { case overdue, dueSoon, normal }

    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text
        self.tone = tone
    }

    /// nil for tasks with no due date and for completed tasks.
    public init?(task: TaskSnapshot, in context: DateContext, locale: Locale = .current) {
        guard let dueDate = task.dueDate else { return nil }
        let time = task.hasDueTime ? " " + Self.timeText(dueDate, context: context, locale: locale) : ""

        switch task.dueStatus(in: context) {
        case .completed, .noDueDate:
            return nil
        case .overdue(let days):
            self.init(text: days == 0 ? "Overdue" + time : "Overdue \(days)d", tone: .overdue)
        case .dueToday:
            self.init(text: "Today" + time, tone: .dueSoon)
        case .dueThisWeek(let daysLeft):
            self.init(text: daysLeft == 0 ? "This week · last day" : "This week", tone: daysLeft == 0 ? .dueSoon : .normal)
        case .upcoming where task.dueIsWeek:
            let first = WeekDue.firstDay(forLastDay: dueDate, calendar: context.calendar)
            self.init(text: "Week of " + Self.format(first, "MMMd", context: context, locale: locale), tone: .normal)
        case .upcoming(1):
            self.init(text: "Tomorrow" + time, tone: .normal)
        case .upcoming(let days) where days < 7:
            self.init(text: Self.format(dueDate, "EEE", context: context, locale: locale) + time, tone: .normal)
        case .upcoming:
            let sameYear = context.calendar.component(.year, from: dueDate) == context.calendar.component(.year, from: context.now)
            self.init(text: Self.format(dueDate, sameYear ? "MMMd" : "yMMMd", context: context, locale: locale) + time, tone: .normal)
        }
    }

    private static func timeText(_ date: Date, context: DateContext, locale: Locale) -> String {
        format(date, "jmm", context: context, locale: locale)
    }

    private static func format(_ date: Date, _ template: String, context: DateContext, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = context.calendar
        formatter.timeZone = context.calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
