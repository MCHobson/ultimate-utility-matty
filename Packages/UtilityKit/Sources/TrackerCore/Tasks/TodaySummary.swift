import Foundation

/// The numbers in Today's metric strip.
public struct TodaySummary: Equatable, Sendable {
    /// Tasks due today or overdue, open or completed today.
    public var total: Int
    /// Of those, how many were completed today.
    public var done: Int
    /// Open tasks past their due date.
    public var overdue: Int
    /// Whole days the oldest overdue task is late (nil when nothing is overdue).
    public var oldestOverdueDays: Int?

    public var remaining: Int { total - done }

    public init(total: Int, done: Int, overdue: Int, oldestOverdueDays: Int?) {
        self.total = total
        self.done = done
        self.overdue = overdue
        self.oldestOverdueDays = oldestOverdueDays
    }

    public init(tasks: [TaskSnapshot], in context: DateContext) {
        var total = 0, done = 0, overdue = 0
        var oldest: Int?
        for task in tasks where task.isRelevantToday(in: context) {
            total += 1
            if task.isCompleted {
                done += 1
            } else if case .overdue(let days) = task.dueStatus(in: context) {
                overdue += 1
                oldest = max(oldest ?? days, days)
            }
        }
        self.init(total: total, done: done, overdue: overdue, oldestOverdueDays: oldest)
    }
}
