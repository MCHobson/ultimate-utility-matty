import Foundation
import Testing
import TrackerCore

@Suite struct WeekDueTests {
    /// Monday-start weeks; Sunday Dec 27 2026 is the last day of the week of Dec 21.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    private func day(_ d: Int, month: Int = 12, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour))!
    }

    @Test func lastDayFollowsTheWeekStartSetting() {
        #expect(WeekDue.lastDay(ofWeekContaining: day(23), calendar: calendar) == calendar.startOfDay(for: day(27)))
        var sundayStart = calendar
        sundayStart.firstWeekday = 1
        #expect(WeekDue.lastDay(ofWeekContaining: day(23), calendar: sundayStart) == calendar.startOfDay(for: day(26)))
        #expect(WeekDue.firstDay(forLastDay: day(27), calendar: calendar) == calendar.startOfDay(for: day(21)))
    }

    @Test func statusAcrossTheWeek() {
        let lastDay = calendar.startOfDay(for: day(27))
        let task = TaskSnapshot(title: "Call the bank", dueDate: lastDay, hasDueTime: true, dueIsWeek: true)
        #expect(!task.hasDueTime, "week tasks never have a time")
        let monday = DateContext(calendar: calendar, now: day(21))
        let sunday = DateContext(calendar: calendar, now: day(27, hour: 23))
        let nextMonday = DateContext(calendar: calendar, now: day(28))
        let weekBefore = DateContext(calendar: calendar, now: day(18))

        #expect(task.dueStatus(in: monday) == .dueThisWeek(daysLeft: 6))
        #expect(task.dueStatus(in: sunday) == .dueThisWeek(daysLeft: 0))
        #expect(task.dueStatus(in: nextMonday) == .overdue(days: 1))
        #expect(task.dueStatus(in: weekBefore) == .upcoming(days: 3), "the week starts in 3 days")

        #expect(TaskSections.section(for: task, in: monday) == .thisWeek)
        #expect(TaskSections.section(for: task, in: nextMonday) == .overdue)
        #expect(TaskSections.section(for: task, in: weekBefore) == .upcoming)
    }

    @Test func labels() {
        let task = TaskSnapshot(title: "Call the bank", dueDate: calendar.startOfDay(for: day(27)), dueIsWeek: true)
        let locale = Locale(identifier: "en_US")
        #expect(DueLabel(task: task, in: DateContext(calendar: calendar, now: day(22)), locale: locale)?.text == "This week")
        let lastDay = DueLabel(task: task, in: DateContext(calendar: calendar, now: day(27)), locale: locale)
        #expect(lastDay?.text == "This week · last day" && lastDay?.tone == .dueSoon)
        #expect(DueLabel(task: task, in: DateContext(calendar: calendar, now: day(14)), locale: locale)?.text == "Week of Dec 21")
    }

    @Test func sectionOrder() {
        let context = DateContext(calendar: calendar, now: day(22))
        let tasks = [
            TaskSnapshot(title: "Week", dueDate: calendar.startOfDay(for: day(27)), dueIsWeek: true),
            TaskSnapshot(title: "Today", dueDate: calendar.startOfDay(for: day(22))),
            TaskSnapshot(title: "Later", dueDate: calendar.startOfDay(for: day(30))),
        ]
        #expect(TaskSections.group(tasks, in: context).map(\.section) == [.today, .thisWeek, .upcoming])
    }
}
