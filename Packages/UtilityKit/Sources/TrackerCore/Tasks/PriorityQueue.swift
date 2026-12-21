import Foundation

/// Orders open tasks for the Today screen's priority queue (PLAN.md §1.1):
/// priority first, then due date, then how far behind the task's goal is.
public enum PriorityQueue {
    /// Returns the open tasks that are overdue or due today, best first.
    ///
    /// Order:
    /// 1. Priority, high to none.
    /// 2. Overdue before due today; among overdue, the most overdue first;
    ///    then by due time (timed tasks by their time, all-day tasks last
    ///    in their day).
    /// 3. Goal pace: tasks for goals that are behind come first.
    /// 4. Oldest created first, then title, so the order is stable.
    public static func today(
        _ tasks: [TaskSnapshot],
        goalPace: [UUID: GoalPace] = [:],
        in context: DateContext
    ) -> [TaskSnapshot] {
        tasks
            .filter { !$0.isCompleted && $0.isRelevantToday(in: context) }
            .sorted { isOrderedBefore($0, $1, goalPace: goalPace, context: context) }
    }

    static func isOrderedBefore(
        _ a: TaskSnapshot,
        _ b: TaskSnapshot,
        goalPace: [UUID: GoalPace],
        context: DateContext
    ) -> Bool {
        if a.priority != b.priority { return a.priority > b.priority }

        let aKey = dueKey(a, context: context)
        let bKey = dueKey(b, context: context)
        if aKey != bKey { return aKey < bKey }

        let aPace = a.goalID.flatMap { goalPace[$0] } ?? .onTrack
        let bPace = b.goalID.flatMap { goalPace[$0] } ?? .onTrack
        if aPace != bPace { return aPace < bPace }

        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }

    /// Sort key for the due date: earlier is more urgent. An all-day task
    /// sorts at the end of its day, after any timed task that day.
    private static func dueKey(_ task: TaskSnapshot, context: DateContext) -> Date {
        guard let dueDate = task.dueDate else { return .distantFuture }
        if task.hasDueTime { return dueDate }
        let startOfDay = context.calendar.startOfDay(for: dueDate)
        return context.calendar.date(byAdding: DateComponents(day: 1, second: -1), to: startOfDay) ?? startOfDay
    }
}
