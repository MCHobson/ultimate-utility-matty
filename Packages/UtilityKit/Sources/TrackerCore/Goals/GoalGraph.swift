import Foundation

/// Everything the goal engines need, with lookups for the hierarchy:
/// long-term goal → milestones → short-term goals → tasks (PLAN.md §2).
public struct GoalGraph: Sendable {
    public let goals: [UUID: GoalSnapshot]
    public let milestones: [UUID: MilestoneSnapshot]
    public let tasks: [TaskSnapshot]
    public let entries: [ProgressEntrySnapshot]
    public let timeEntries: [TimeEntrySnapshot]

    public init(
        goals: [GoalSnapshot],
        milestones: [MilestoneSnapshot] = [],
        tasks: [TaskSnapshot] = [],
        entries: [ProgressEntrySnapshot] = [],
        timeEntries: [TimeEntrySnapshot] = []
    ) {
        self.goals = Dictionary(goals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.milestones = Dictionary(milestones.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.tasks = tasks
        self.entries = entries
        self.timeEntries = timeEntries
    }

    /// Milestones of a goal, in their display order.
    public func milestones(of goalID: UUID) -> [MilestoneSnapshot] {
        milestones.values.filter { $0.goalID == goalID }.sorted { ($0.order, $0.title) < ($1.order, $1.title) }
    }

    /// Short-term goals directly under a goal (not those under its milestones).
    public func childGoals(ofGoal goalID: UUID) -> [GoalSnapshot] {
        goals.values.filter { $0.parentGoalID == goalID }.sorted { $0.title < $1.title }
    }

    public func childGoals(ofMilestone milestoneID: UUID) -> [GoalSnapshot] {
        goals.values.filter { $0.parentMilestoneID == milestoneID }.sorted { $0.title < $1.title }
    }

    public func tasks(ofGoal goalID: UUID) -> [TaskSnapshot] {
        tasks.filter { $0.goalID == goalID }
    }

    public func tasks(ofMilestone milestoneID: UUID) -> [TaskSnapshot] {
        tasks.filter { $0.milestoneID == milestoneID }
    }

    /// Every short-term goal anywhere under this goal, through milestones too.
    /// Short-term goals can't nest, but this walks every level with a
    /// visited set so bad data (even a cycle) can't hide tasks or hang.
    public func descendantGoals(of goalID: UUID) -> [GoalSnapshot] {
        var visited: Set<UUID> = [goalID]
        var result: [GoalSnapshot] = []
        var queue = [goalID]
        while let current = queue.popLast() {
            let children = childGoals(ofGoal: current) + milestones(of: current).flatMap { childGoals(ofMilestone: $0.id) }
            for child in children where visited.insert(child.id).inserted {
                result.append(child)
                queue.append(child.id)
            }
        }
        return result
    }

    /// Every task that counts toward this goal: its own, its milestones',
    /// and its short-term goals' (and their milestones').
    public func allTasks(under goalID: UUID) -> [TaskSnapshot] {
        let goalIDs = Set([goalID] + descendantGoals(of: goalID).map(\.id))
        let milestoneIDs = Set(goalIDs.flatMap { milestones(of: $0).map(\.id) })
        return tasks.filter { task in
            if let id = task.goalID, goalIDs.contains(id) { return true }
            if let id = task.milestoneID, milestoneIDs.contains(id) { return true }
            return false
        }
    }

    public func entries(of goalID: UUID) -> [ProgressEntrySnapshot] {
        entries.filter { $0.goalID == goalID }.sorted { $0.date < $1.date }
    }
}
