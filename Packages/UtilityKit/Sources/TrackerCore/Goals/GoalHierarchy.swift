import Foundation

/// The rules for where things can sit in the hierarchy (PLAN.md §2).
public enum GoalHierarchy {
    public enum Violation: Error, Equatable, Sendable {
        case longTermGoalCannotHaveParent
        case parentMustBeLongTermGoal
        case parentNotFound
        case bothGoalAndMilestoneParent
        case taskLinkedToGoalAndMilestone
    }

    /// Checks a goal's parent links against the graph.
    public static func validate(_ goal: GoalSnapshot, in graph: GoalGraph) -> Violation? {
        if goal.parentGoalID != nil && goal.parentMilestoneID != nil { return .bothGoalAndMilestoneParent }
        switch goal.horizon {
        case .longTerm:
            if goal.parentGoalID != nil || goal.parentMilestoneID != nil { return .longTermGoalCannotHaveParent }
        case .shortTerm:
            if let parentID = goal.parentGoalID {
                guard let parent = graph.goals[parentID] else { return .parentNotFound }
                if parent.horizon != .longTerm { return .parentMustBeLongTermGoal }
            }
            if let milestoneID = goal.parentMilestoneID {
                guard let milestone = graph.milestones[milestoneID] else { return .parentNotFound }
                guard let owner = graph.goals[milestone.goalID] else { return .parentNotFound }
                if owner.horizon != .longTerm { return .parentMustBeLongTermGoal }
            }
        }
        return nil
    }

    public static func validate(_ task: TaskSnapshot) -> Violation? {
        task.goalID != nil && task.milestoneID != nil ? .taskLinkedToGoalAndMilestone : nil
    }
}
