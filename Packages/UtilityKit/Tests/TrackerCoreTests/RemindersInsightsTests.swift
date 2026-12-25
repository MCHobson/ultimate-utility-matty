import Foundation
import Testing
@testable import TrackerCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    calendar.firstWeekday = 2
    calendar.locale = Locale(identifier: "en_US")
    return calendar
}()

private func dec(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

@Suite struct NotificationPlannerTests {
    let now = DateContext(calendar: calendar, now: dec(10, 12))

    @Test func timedTaskRemindsBeforeItsTime() {
        let task = TaskSnapshot(title: "Call bank", dueDate: dec(10, 17), hasDueTime: true, reminderOffsetMinutes: 30)
        let plan = NotificationPlanner.plan(tasks: [task], runningTimer: nil, settings: .init(), context: now)
        #expect(plan.count == 1)
        #expect(plan[0].fireDate == dec(10, 16, 30))
        #expect(plan[0].body.replacingOccurrences(of: "\u{202F}", with: " ") == "Due at 5:00 PM")
        #expect(plan[0].id.hasPrefix(NotificationPlanner.idPrefix))
    }

    @Test func allDayTaskUsesTheDefaultTime() {
        let today = TaskSnapshot(title: "Pay rent", dueDate: dec(11), reminderOffsetMinutes: 0)
        let dayBefore = TaskSnapshot(title: "Renew passport", dueDate: dec(12), reminderOffsetMinutes: 1_440)
        let plan = NotificationPlanner.plan(tasks: [today, dayBefore], runningTimer: nil,
                                            settings: .init(allDayHour: 8, allDayMinute: 30), context: now)
        #expect(plan.map(\.fireDate) == [dec(11, 8, 30), dec(11, 8, 30)])
        #expect(Set(plan.map(\.body)) == ["Due today", "Due tomorrow"])
    }

    @Test func skipsPastCompletedAndUnreminded() {
        let past = TaskSnapshot(title: "Past", dueDate: dec(10, 9), hasDueTime: true, reminderOffsetMinutes: 0)
        let done = TaskSnapshot(title: "Done", dueDate: dec(11), completedAt: dec(9), reminderOffsetMinutes: 0)
        let none = TaskSnapshot(title: "None", dueDate: dec(11))
        #expect(NotificationPlanner.plan(tasks: [past, done, none], runningTimer: nil, settings: .init(), context: now).isEmpty)
    }

    @Test func repeatingTaskSchedulesUpcomingOccurrences() {
        let info = RecurrenceInfo(rule: RecurrenceRule(frequency: .daily), anchor: dec(1, 7), completions: [])
        let task = TaskSnapshot(title: "Stretch", dueDate: dec(11, 7), hasDueTime: true, recurrence: info, reminderOffsetMinutes: 0)
        let plan = NotificationPlanner.plan(tasks: [task], runningTimer: nil, settings: .init(), context: now)
        #expect(plan.count == NotificationPlanner.occurrencesPerTask)
        #expect(plan.first?.fireDate == dec(11, 7))
        #expect(Set(plan.map(\.id)).count == plan.count)

        var paused = info
        paused.pauses = [PauseSnapshot(start: dec(9))]
        let pausedTask = TaskSnapshot(title: "Stretch", dueDate: dec(11, 7), hasDueTime: true, recurrence: paused, reminderOffsetMinutes: 0)
        #expect(NotificationPlanner.plan(tasks: [pausedTask], runningTimer: nil, settings: .init(), context: now).isEmpty)
    }

    @Test func timerCheckComesFirstAndLimitHolds() {
        let entry = TimeEntrySnapshot(start: dec(10, 11), end: nil)
        let tasks = (0..<100).map { TaskSnapshot(title: "T\($0)", dueDate: dec(20), reminderOffsetMinutes: 0) }
        let plan = NotificationPlanner.plan(tasks: tasks, runningTimer: .init(entry: entry, title: "Study"),
                                            settings: .init(), context: now)
        #expect(plan.count == NotificationPlanner.defaultLimit)
        #expect(plan[0].kind == .timer(entryID: entry.id))
        #expect(plan[0].fireDate == dec(10, 14))

        let off = NotificationPlanner.plan(tasks: [], runningTimer: .init(entry: entry, title: "Study"),
                                           settings: .init(timerCheck: false), context: now)
        #expect(off.isEmpty)
    }

    @Test func choiceTitles() {
        #expect(ReminderChoice.title(0, hasDueTime: true) == "At the time")
        #expect(ReminderChoice.title(60, hasDueTime: true) == "1 hour before")
        #expect(ReminderChoice.title(1_440, hasDueTime: false) == "The day before")
    }
}

@Suite struct InsightsEngineTests {
    let now = DateContext(calendar: calendar, now: dec(20, 15))

    @Test func countsCompletionsOnTimeAndDeltas() {
        let tasks = [
            TaskSnapshot(title: "On time", dueDate: dec(18), completedAt: dec(18, 20)),
            TaskSnapshot(title: "Late", dueDate: dec(16), completedAt: dec(17, 9)),
            TaskSnapshot(title: "No date", completedAt: dec(19, 9)),
            TaskSnapshot(title: "Last week", dueDate: dec(10), completedAt: dec(10, 9)),
            TaskSnapshot(title: "Overdue", dueDate: dec(15)),
        ]
        let report = InsightsEngine.report(tasks: tasks, timeEntries: [], range: .week, context: now)
        #expect(report.interval.start == dec(14))
        #expect(report.completed.current == 3 && report.completed.previous == 1)
        #expect(report.onTime.current == 0.5 && report.onTime.previous == 1)
        #expect(report.overdueNow == 1)
        #expect(report.days.count == 7)
        #expect(report.days.last?.completed == 0 && report.days[5].completed == 1)
        #expect(InsightsText.delta(3, 1) == "+2")
        #expect(InsightsText.delta(0.5, 1.0) == "−50 pts")
    }

    @Test func repeatingCompletionsAndHabitConsistency() {
        // Daily from Dec 10; done every day except Dec 15 and 16.
        let done = (10...19).filter { $0 != 15 && $0 != 16 }.map {
            CompletionSnapshot(occurrenceDate: dec($0), completedAt: dec($0, 18))
        }
        let info = RecurrenceInfo(rule: RecurrenceRule(frequency: .daily), anchor: dec(10), completions: done)
        let task = TaskSnapshot(title: "Read", dueDate: dec(20), recurrence: info)
        let report = InsightsEngine.report(tasks: [task], timeEntries: [], range: .week, context: now)
        // Dec 14–19 settled: 14, 17, 18, 19 done; 15, 16 missed. Dec 20 is open.
        #expect(report.completed.current == 4)
        #expect(report.habitConsistency.current == 4.0 / 6.0)
        #expect(report.habitConsistency.previous == 1)
        #expect(report.onTime.current == 1)
    }

    @Test func focusTimeAndTopTargets() {
        let a = UUID(), b = UUID()
        let entries = [
            TimeEntrySnapshot(taskID: a, start: dec(19, 9), end: dec(19, 11)),
            TimeEntrySnapshot(taskID: b, start: dec(20, 14), end: nil),           // running, 1h so far
            TimeEntrySnapshot(taskID: a, start: dec(12, 9), end: dec(12, 10)),    // previous range
        ]
        let report = InsightsEngine.report(tasks: [], timeEntries: entries, range: .week, context: now)
        #expect(report.focusSeconds.current == 3 * 3600)
        #expect(report.focusSeconds.previous == 3600)
        #expect(report.topTime.map(\.target) == [.task(a), .task(b)])
        #expect(report.days.last?.focusSeconds == 3600)
        #expect(InsightsText.delta(seconds: 3 * 3600, 3600) == "+2h")
    }
}
