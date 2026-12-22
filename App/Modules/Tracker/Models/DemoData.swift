import Foundation
import SwiftData
import TrackerCore

/// Sample data for screenshots and UI tests. Only ever seeded into a
/// throwaway in-memory store (launch argument `-demoData`).
enum DemoData {
    @MainActor
    static func seed(into context: ModelContext, now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, hour: Int? = nil) -> Date {
            let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            guard let hour else { return date }
            return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
        }

        let study = TaskCategory(name: "Study", colorKey: "indigo", order: 0)
        let money = TaskCategory(name: "Money", colorKey: "teal", order: 1)
        let health = TaskCategory(name: "Health", colorKey: "olive", order: 2)
        let admin = TaskCategory(name: "Admin", colorKey: "slate", order: 3)
        [study, money, health, admin].forEach(context.insert)

        func task(
            _ title: String,
            _ priority: Priority = .none,
            due: Date? = nil,
            timed: Bool = false,
            category: TaskCategory? = nil,
            done: Date? = nil,
            subtasks: [(String, Bool)] = []
        ) {
            let item = TaskItem(title: title, createdAt: day(-10))
            item.priority = priority
            item.dueDate = due
            item.hasDueTime = timed
            item.category = category
            item.completedAt = done
            context.insert(item)
            item.subtasks = subtasks.enumerated().map { index, entry in
                Subtask(title: entry.0, isDone: entry.1, order: index)
            }
        }

        task("Submit practice test A", .high, due: day(-1), category: study,
             subtasks: [("Review weak areas", true), ("Take the test", false), ("Log the score", false)])
        task("Set aside $10 from paycheck", .medium, due: day(0), category: money)
        task("Watch module 4", .medium, due: day(0, hour: 17), timed: true, category: study)
        task("Read 20 pages", .low, due: day(0), category: health)
        task("Renew car registration", .low, due: day(4), category: admin)
        task("Book dentist appointment", due: day(9), category: health)
        task("Plan next quarter's budget", .medium, category: money)
        task("Organize desk")
        task("Pay phone bill", .high, due: day(0), category: money, done: now.addingTimeInterval(-3_600))
        task("Morning run", category: health, done: now.addingTimeInterval(-20_000))
    }
}
