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
            subtasks: [(String, Bool)] = [],
            goal: Goal? = nil,
            milestone: Milestone? = nil
        ) -> TaskItem {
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
            item.goal = goal
            item.milestone = milestone
            return item
        }

        func goal(
            _ title: String,
            _ horizon: GoalHorizon,
            _ measurement: GoalMeasurement,
            target: Double? = nil,
            start: Double? = nil,
            unit: String = "",
            startDay: Int = -60,
            dueDay: Int? = nil,
            parentMilestone: Milestone? = nil
        ) -> Goal {
            let goal = Goal(title: title)
            goal.horizon = horizon
            goal.measurement = measurement
            goal.targetValue = target
            goal.startValue = start
            goal.unit = unit
            goal.startDate = day(startDay)
            goal.dueDate = dueDay.map { day($0) }
            goal.createdAt = day(startDay)
            context.insert(goal)
            goal.parentMilestone = parentMilestone
            return goal
        }

        func milestone(_ title: String, of goal: Goal, order: Int, dueDay: Int? = nil) -> Milestone {
            let milestone = Milestone(title: title, order: order)
            milestone.dueDate = dueDay.map { day($0) }
            context.insert(milestone)
            milestone.goal = goal
            return milestone
        }

        // Long-term → milestones → short-term → tasks (the plan's AWS example).
        let aws = goal("Get AWS certified", .longTerm, .milestoneBased, dueDay: 100)
        let course = milestone("Finish the course", of: aws, order: 0, dueDay: 20)
        let practice = milestone("Pass practice exams", of: aws, order: 1, dueDay: 50)
        let exam = milestone("Pass the real exam", of: aws, order: 2, dueDay: 100)
        let modules = goal("Finish 4 modules", .shortTerm, .taskBased, startDay: -40, dueDay: 14, parentMilestone: course)
        _ = task("Module 1", due: day(-30), category: study, done: day(-31), goal: modules)
        _ = task("Module 2", due: day(-20), category: study, done: day(-19), goal: modules)
        _ = task("Module 3", due: day(-8), category: study, done: day(-9), goal: modules)

        let savings = goal("Save $100", .shortTerm, .numeric, target: 100, unit: "$", startDay: -50, dueDay: 30)
        for (offset, amount) in [(-42, 10.0), (-28, 10), (-14, 20), (-1, 30)] {
            let entry = ProgressEntry(value: amount, date: day(offset))
            context.insert(entry)
            entry.goal = savings
        }

        let weight = goal("Reach 185 lbs", .longTerm, .targetValue, target: 185, start: 200, unit: "lbs", startDay: -90, dueDay: 90)
        for (offset, value) in [(-60, 197.0), (-30, 194), (-3, 191)] {
            let entry = ProgressEntry(value: value, date: day(offset))
            context.insert(entry)
            entry.goal = weight
        }

        let exercise = goal("Exercise 3 times a week", .shortTerm, .frequency, target: 3, startDay: -30)
        let study100 = goal("Study for 100 hours", .longTerm, .duration, target: 100, startDay: -60, dueDay: 120)
        for offset in stride(from: -50, through: -1, by: 3) {
            let entry = TimeEntry(start: day(offset, hour: 19), end: day(offset, hour: 21))
            context.insert(entry)
            entry.goal = study100
        }

        let practiceA = task("Submit practice test A", .high, due: day(-1), category: study,
                 subtasks: [("Review weak areas", true), ("Take the test", false), ("Log the score", false)],
                 milestone: practice)
        let reviewTime = TimeEntry(start: day(-2, hour: 18), end: day(-2, hour: 19).addingTimeInterval(20 * 60))
        context.insert(reviewTime)
        reviewTime.task = practiceA
        _ = task("Practice test B", .medium, due: day(10), category: study, milestone: practice)
        _ = task("Book the exam", due: day(30), category: study, milestone: exam)
        _ = task("Set aside $10 from paycheck", .medium, due: day(0), category: money, goal: savings)
        let module4 = task("Watch module 4", .medium, due: day(0, hour: 17), timed: true, category: study, goal: modules)
        // A timer started 25 minutes ago, plus earlier sessions on the same task.
        let running = TimeEntry(start: now.addingTimeInterval(-25 * 60), end: nil)
        context.insert(running)
        running.task = module4
        let earlier = TimeEntry(start: day(-1, hour: 20), end: day(-1, hour: 20).addingTimeInterval(50 * 60))
        context.insert(earlier)
        earlier.task = module4
        _ = task("Read 20 pages", .low, due: day(0), category: health)
        _ = task("Renew car registration", .low, due: day(4), category: admin)
        _ = task("Book dentist appointment", due: day(9), category: health)
        _ = task("Plan next quarter's budget", .medium, category: money)
        _ = task("Organize desk")
        _ = task("Pay phone bill", .high, due: day(0), category: money, done: now.addingTimeInterval(-3_600))
        _ = task("Morning run", category: health, done: now.addingTimeInterval(-20_000), goal: exercise)
        _ = task("Gym: legs", category: health, done: day(-1, hour: 7), goal: exercise)
    }
}
