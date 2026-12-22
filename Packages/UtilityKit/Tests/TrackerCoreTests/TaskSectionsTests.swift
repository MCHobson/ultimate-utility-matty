import Foundation
import Testing
@testable import TrackerCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// Monday 2026-12-21 14:00 New York.
private let context = DateContext(calendar: calendar, now: date(21, 14))
private let us = Locale(identifier: "en_US")

@Suite struct TaskSectionsTests {
    @Test func groupsInDisplayOrderAndSkipsEmpty() {
        let tasks = [
            TaskSnapshot(title: "Someday"),
            TaskSnapshot(title: "Done", completedAt: date(21, 9)),
            TaskSnapshot(title: "Late", dueDate: date(19)),
            TaskSnapshot(title: "Next week", dueDate: date(28)),
        ]
        let groups = TaskSections.group(tasks, in: context)
        #expect(groups.map(\.section) == [.overdue, .upcoming, .someday, .completed])
    }

    @Test func upcomingIsSoonestFirstThenPriority() {
        let tasks = [
            TaskSnapshot(title: "Fri low", priority: .low, dueDate: date(25)),
            TaskSnapshot(title: "Wed", dueDate: date(23)),
            TaskSnapshot(title: "Fri high", priority: .high, dueDate: date(25)),
        ]
        let upcoming = TaskSections.group(tasks, in: context).first { $0.section == .upcoming }
        #expect(upcoming?.tasks.map(\.title) == ["Wed", "Fri high", "Fri low"])
    }

    @Test func completedIsMostRecentFirst() {
        let tasks = [
            TaskSnapshot(title: "Monday", completedAt: date(21, 8)),
            TaskSnapshot(title: "Sunday", completedAt: date(20, 8)),
            TaskSnapshot(title: "Monday later", completedAt: date(21, 12)),
        ]
        #expect(TaskSections.group(tasks, in: context).first?.tasks.map(\.title) == ["Monday later", "Monday", "Sunday"])
    }
}

@Suite struct DueLabelTests {
    private func label(_ task: TaskSnapshot) -> DueLabel? {
        DueLabel(task: task, in: context, locale: us)
    }

    @Test func noLabelWithoutDateOrWhenDone() {
        #expect(label(TaskSnapshot(title: "x")) == nil)
        #expect(label(TaskSnapshot(title: "x", dueDate: date(21), completedAt: date(21, 9))) == nil)
    }

    @Test func overdueAndToday() {
        #expect(label(TaskSnapshot(title: "x", dueDate: date(18))) == DueLabel(text: "Overdue 3d", tone: .overdue))
        #expect(label(TaskSnapshot(title: "x", dueDate: date(21)))?.text == "Today")
        #expect(label(TaskSnapshot(title: "x", dueDate: date(21)))?.tone == .dueSoon)
        #expect(label(TaskSnapshot(title: "x", dueDate: date(21, 17), hasDueTime: true))?.text == "Today 5:00\u{202F}PM"
            || label(TaskSnapshot(title: "x", dueDate: date(21, 17), hasDueTime: true))?.text == "Today 5:00 PM")
        #expect(label(TaskSnapshot(title: "x", dueDate: date(21, 9), hasDueTime: true))?.tone == .overdue)
    }

    @Test func upcomingUsesTomorrowWeekdayThenDate() {
        #expect(label(TaskSnapshot(title: "x", dueDate: date(22)))?.text == "Tomorrow")
        #expect(label(TaskSnapshot(title: "x", dueDate: date(25)))?.text == "Fri")
        #expect(label(TaskSnapshot(title: "x", dueDate: date(30)))?.text == "Dec 30")
        #expect(label(TaskSnapshot(title: "x", dueDate: date(14, month: 1, year: 2027)))?.text == "Jan 14, 2027")
    }
}

@Suite struct CategoryPaletteTests {
    @Test func sevenDistinctKeys() {
        #expect(Set(CategoryPalette.colors.map(\.key)).count == 7)
    }

    @Test func unknownKeyFallsBackToSlate() {
        #expect(CategoryPalette.color(forKey: "neon").key == "slate")
    }

    @Test func nextUnusedSkipsTakenColors() {
        #expect(CategoryPalette.nextUnused(after: []).key == "indigo")
        #expect(CategoryPalette.nextUnused(after: ["indigo", "teal"]).key == "olive")
        let all = CategoryPalette.colors.map(\.key)
        #expect(CategoryPalette.nextUnused(after: all).key == "indigo")
    }
}
