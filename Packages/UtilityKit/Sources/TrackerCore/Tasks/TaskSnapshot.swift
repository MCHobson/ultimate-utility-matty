import Foundation

/// A plain, platform-independent copy of a task, as the engines see it.
/// The app maps its SwiftData models to and from this type.
public struct TaskSnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var priority: Priority
    /// When the task is due. With `hasDueTime == false` only the day counts.
    public var dueDate: Date?
    public var hasDueTime: Bool
    /// Due "sometime this week": `dueDate` is the week's last day, and the
    /// task counts as due all week (never with a time).
    public var dueIsWeek: Bool
    public var completedAt: Date?
    public var createdAt: Date
    public var categoryID: UUID?
    /// The goal this task counts toward, if any. A task links to a goal
    /// *or* a milestone, never both (PLAN.md §2).
    public var goalID: UUID?
    public var milestoneID: UUID?
    /// Set for repeating tasks: the rule, its completion log and pauses.
    public var recurrence: RecurrenceInfo?
    /// Minutes before the due moment to remind (0 = at the time). For a task
    /// without a due time the due moment is the default reminder time that day.
    public var reminderOffsetMinutes: Int?

    public init(
        id: UUID = UUID(),
        title: String,
        priority: Priority = .none,
        dueDate: Date? = nil,
        hasDueTime: Bool = false,
        dueIsWeek: Bool = false,
        completedAt: Date? = nil,
        createdAt: Date = Date(),
        categoryID: UUID? = nil,
        goalID: UUID? = nil,
        milestoneID: UUID? = nil,
        recurrence: RecurrenceInfo? = nil,
        reminderOffsetMinutes: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.priority = priority
        self.dueDate = dueDate
        self.hasDueTime = hasDueTime && !dueIsWeek
        self.dueIsWeek = dueIsWeek
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.categoryID = categoryID
        self.goalID = goalID
        self.milestoneID = milestoneID
        self.recurrence = recurrence
        self.reminderOffsetMinutes = reminderOffsetMinutes
    }

    public var isCompleted: Bool { completedAt != nil }
    public var isRecurring: Bool { recurrence != nil }

    /// Times this task was completed: each logged occurrence for a repeating
    /// task, or its one completion.
    public var completionDates: [Date] {
        if let recurrence { return recurrence.completions.map(\.completedAt) + (completedAt.map { [$0] } ?? []) }
        return completedAt.map { [$0] } ?? []
    }
}

/// Whether a goal is ahead of, on, or behind the pace needed to finish on time.
/// Used as a tie-breaker in the priority queue and for the ▲ ● ▼ indicators.
public enum GoalPace: Int, Comparable, Sendable {
    case behind = 0, onTrack, ahead

    public static func < (lhs: GoalPace, rhs: GoalPace) -> Bool { lhs.rawValue < rhs.rawValue }
}
