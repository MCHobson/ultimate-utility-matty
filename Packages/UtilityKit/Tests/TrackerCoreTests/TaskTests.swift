import Foundation
import Testing
@testable import TrackerCore

/// Fixed clock: Monday 2026-12-21 14:00 in New York.
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

private let context = DateContext(calendar: calendar, now: date(21, 14))

@Suite struct DueStatusTests {
    @Test func noDueDateAndCompleted() {
        #expect(TaskSnapshot(title: "Someday").dueStatus(in: context) == .noDueDate)
        let done = TaskSnapshot(title: "Done", dueDate: date(19), completedAt: date(20, 9))
        #expect(done.dueStatus(in: context) == .completed)
    }

    @Test func allDayTaskIsDueAllDayAndOverdueTheNextDay() {
        #expect(TaskSnapshot(title: "Today", dueDate: date(21)).dueStatus(in: context) == .dueToday)
        #expect(TaskSnapshot(title: "Yesterday", dueDate: date(20)).dueStatus(in: context) == .overdue(days: 1))
        #expect(TaskSnapshot(title: "Last week", dueDate: date(14)).dueStatus(in: context) == .overdue(days: 7))
    }

    @Test func timedTaskIsOverdueOnceItsTimePasses() {
        let morning = TaskSnapshot(title: "9 AM call", dueDate: date(21, 9), hasDueTime: true)
        let evening = TaskSnapshot(title: "5 PM", dueDate: date(21, 17), hasDueTime: true)
        #expect(morning.dueStatus(in: context) == .overdue(days: 0))
        #expect(evening.dueStatus(in: context) == .dueToday)
    }

    @Test func upcomingCountsCalendarDays() {
        #expect(TaskSnapshot(title: "Tomorrow 8 AM", dueDate: date(22, 8), hasDueTime: true).dueStatus(in: context) == .upcoming(days: 1))
        #expect(TaskSnapshot(title: "New year", dueDate: date(1, month: 1).addingTimeInterval(365 * 86_400)).dueStatus(in: context) == .upcoming(days: 11))
    }

    @Test func lateEveningInNewYorkIsStillTheSameDay() {
        // 23:30 local is already the next day in UTC; it must still be "today".
        let lateNight = DateContext(calendar: calendar, now: date(21, 23, 30))
        #expect(TaskSnapshot(title: "Today", dueDate: date(21)).dueStatus(in: lateNight) == .dueToday)
    }
}

@Suite struct PriorityQueueTests {
    @Test func onlyOpenTasksDueTodayOrOverdue() {
        let tasks = [
            TaskSnapshot(title: "Due today", dueDate: date(21)),
            TaskSnapshot(title: "Overdue", dueDate: date(19)),
            TaskSnapshot(title: "Tomorrow", dueDate: date(22)),
            TaskSnapshot(title: "No date"),
            TaskSnapshot(title: "Done today", dueDate: date(21), completedAt: date(21, 10)),
        ]
        let titles = PriorityQueue.today(tasks, in: context).map(\.title)
        #expect(Set(titles) == ["Due today", "Overdue"])
    }

    @Test func priorityBeatsDueDate() {
        let tasks = [
            TaskSnapshot(title: "Low, very late", priority: .low, dueDate: date(10)),
            TaskSnapshot(title: "High, today", priority: .high, dueDate: date(21)),
        ]
        #expect(PriorityQueue.today(tasks, in: context).map(\.title) == ["High, today", "Low, very late"])
    }

    @Test func samePriorityMostOverdueThenTimedThenAllDay() {
        let tasks = [
            TaskSnapshot(title: "All day today", priority: .medium, dueDate: date(21)),
            TaskSnapshot(title: "5 PM today", priority: .medium, dueDate: date(21, 17), hasDueTime: true),
            TaskSnapshot(title: "1 day late", priority: .medium, dueDate: date(20)),
            TaskSnapshot(title: "3 days late", priority: .medium, dueDate: date(18)),
        ]
        #expect(PriorityQueue.today(tasks, in: context).map(\.title) == [
            "3 days late", "1 day late", "5 PM today", "All day today",
        ])
    }

    @Test func goalBehindPaceBreaksTies() {
        let behindGoal = UUID(), aheadGoal = UUID()
        let created = date(1)
        let tasks = [
            TaskSnapshot(title: "Ahead goal", priority: .medium, dueDate: date(21), createdAt: created, goalID: aheadGoal),
            TaskSnapshot(title: "No goal", priority: .medium, dueDate: date(21), createdAt: created),
            TaskSnapshot(title: "Behind goal", priority: .medium, dueDate: date(21), createdAt: created, goalID: behindGoal),
        ]
        let ordered = PriorityQueue.today(tasks, goalPace: [behindGoal: .behind, aheadGoal: .ahead], in: context)
        #expect(ordered.map(\.title) == ["Behind goal", "No goal", "Ahead goal"])
    }

    @Test func finalTieBreakIsCreationThenTitle() {
        let tasks = [
            TaskSnapshot(title: "b", dueDate: date(21), createdAt: date(2)),
            TaskSnapshot(title: "c", dueDate: date(21), createdAt: date(1)),
            TaskSnapshot(title: "a", dueDate: date(21), createdAt: date(2)),
        ]
        #expect(PriorityQueue.today(tasks, in: context).map(\.title) == ["c", "a", "b"])
    }
}

@Suite struct TodaySummaryTests {
    @Test func countsMatchTheMetricStrip() {
        let tasks = [
            TaskSnapshot(title: "Done today", dueDate: date(21), completedAt: date(21, 9)),
            TaskSnapshot(title: "Done early, due tomorrow", dueDate: date(22), completedAt: date(21, 10)),
            TaskSnapshot(title: "Open today", dueDate: date(21)),
            TaskSnapshot(title: "2 days late", dueDate: date(19)),
            TaskSnapshot(title: "5 days late", dueDate: date(16)),
            TaskSnapshot(title: "Done yesterday", dueDate: date(20), completedAt: date(20, 18)),
            TaskSnapshot(title: "Next week", dueDate: date(28)),
        ]
        let summary = TodaySummary(tasks: tasks, in: context)
        #expect(summary == TodaySummary(total: 5, done: 2, overdue: 2, oldestOverdueDays: 5))
        #expect(summary.remaining == 3)
    }

    @Test func emptyDay() {
        #expect(TodaySummary(tasks: [], in: context) == TodaySummary(total: 0, done: 0, overdue: 0, oldestOverdueDays: nil))
    }
}
