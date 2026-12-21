import Foundation

public enum Priority: Int, Codable, CaseIterable, Comparable, Sendable {
    case none = 0, low, medium, high

    public static func < (lhs: Priority, rhs: Priority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Long-term goals sit at the top. Short-term goals sit under a long-term
/// goal, under a milestone, or stand alone (PLAN.md §2).
public enum GoalHorizon: String, Codable, CaseIterable, Sendable {
    case longTerm, shortTerm
}

/// How a goal's progress is measured (PLAN.md §2, "Goal measurement types").
public enum GoalMeasurement: String, Codable, CaseIterable, Sendable {
    /// Complete N linked tasks.
    case taskBased
    /// Sum of logged amounts toward a target ("Save $10,000").
    case numeric
    /// Latest logged value toward a target, up or down ("Reach 185 lbs").
    case targetValue
    /// N completions per period ("Exercise 3 times a week").
    case frequency
    /// Logged time toward a target ("Study 100 hours").
    case duration
    /// Completed milestones ("Earn a certification").
    case milestoneBased
    /// On-time completion rate of linked recurring tasks ("Read every day").
    case habitBased
}

/// Thresholds for earning and keeping the Habit badge (PLAN.md §3.1).
public struct HabitThresholds: Codable, Equatable, Sendable {
    /// Consecutive completions needed to earn the badge.
    public var badgeStreak: Int
    /// Consecutive completions needed to earn a grace pass.
    public var gracePassInterval: Int
    /// Grace passes that can be held at once (passes don't stack).
    public var maxGracePasses: Int

    public static let `default` = HabitThresholds(badgeStreak: 5, gracePassInterval: 8, maxGracePasses: 1)

    public init(badgeStreak: Int, gracePassInterval: Int, maxGracePasses: Int) {
        self.badgeStreak = max(1, badgeStreak)
        self.gracePassInterval = max(1, gracePassInterval)
        self.maxGracePasses = max(0, maxGracePasses)
    }
}
