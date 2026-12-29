import Foundation

public enum GoalStatus: String, Codable, CaseIterable, Sendable {
    case active, paused, completed, archived
}

/// The period a frequency goal counts in ("3 times a week").
public enum FrequencyPeriod: String, Codable, CaseIterable, Sendable {
    case week, month
}

public struct GoalSnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var horizon: GoalHorizon
    public var measurement: GoalMeasurement
    /// Target for task-based (count), numeric (amount), target-value (the
    /// value to reach), frequency (count per period) and duration (hours).
    public var targetValue: Double?
    /// Where a target-value goal started ("from 200 lbs").
    public var startValue: Double?
    public var frequencyPeriod: FrequencyPeriod
    public var startDate: Date
    public var dueDate: Date?
    public var status: GoalStatus
    /// Short-term goals only: the long-term goal *or* milestone they sit under.
    public var parentGoalID: UUID?
    public var parentMilestoneID: UUID?
    /// Value milestones are live: they un-check when the value moves back
    /// past them by more than this (in the goal's unit; 0 = right away).
    public var milestoneGrace: Double

    public init(
        id: UUID = UUID(),
        title: String,
        horizon: GoalHorizon,
        measurement: GoalMeasurement,
        targetValue: Double? = nil,
        startValue: Double? = nil,
        frequencyPeriod: FrequencyPeriod = .week,
        startDate: Date,
        dueDate: Date? = nil,
        status: GoalStatus = .active,
        parentGoalID: UUID? = nil,
        parentMilestoneID: UUID? = nil,
        milestoneGrace: Double = 0
    ) {
        self.id = id
        self.title = title
        self.milestoneGrace = max(0, milestoneGrace)
        self.horizon = horizon
        self.measurement = measurement
        self.targetValue = targetValue
        self.startValue = startValue
        self.frequencyPeriod = frequencyPeriod
        self.startDate = startDate
        self.dueDate = dueDate
        self.status = status
        self.parentGoalID = parentGoalID
        self.parentMilestoneID = parentMilestoneID
    }
}

public struct MilestoneSnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// Always set: milestones belong to a goal (decision 2).
    public var goalID: UUID
    public var title: String
    public var dueDate: Date?
    public var completedAt: Date?
    /// Complete automatically once everything under it is done.
    public var autoComplete: Bool
    /// Share of a milestone-based goal (default 1 = equal shares).
    public var weight: Double
    public var order: Int
    /// Target-value and numeric goals: the value that completes this milestone
    /// ("Reach 205 lbs", "$500 saved"), checked against the goal's log.
    public var checkpointValue: Double?

    public init(
        id: UUID = UUID(),
        goalID: UUID,
        title: String,
        dueDate: Date? = nil,
        completedAt: Date? = nil,
        autoComplete: Bool = true,
        weight: Double = 1,
        order: Int = 0,
        checkpointValue: Double? = nil
    ) {
        self.id = id
        self.goalID = goalID
        self.title = title
        self.dueDate = dueDate
        self.completedAt = completedAt
        self.autoComplete = autoComplete
        self.weight = weight
        self.order = order
        self.checkpointValue = checkpointValue
    }
}

/// A manual log for numeric and target-value goals ("+$20", "weighed 191").
public struct ProgressEntrySnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var goalID: UUID
    public var date: Date
    public var value: Double

    public init(id: UUID = UUID(), goalID: UUID, date: Date, value: Double) {
        self.id = id
        self.goalID = goalID
        self.date = date
        self.value = value
    }
}

/// Time logged by the timer or by hand, on a task or directly on a goal.
public struct TimeEntrySnapshot: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var taskID: UUID?
    public var goalID: UUID?
    public var start: Date
    /// nil while a timer is running.
    public var end: Date?

    public init(id: UUID = UUID(), taskID: UUID? = nil, goalID: UUID? = nil, start: Date, end: Date?) {
        self.id = id
        self.taskID = taskID
        self.goalID = goalID
        self.start = start
        self.end = end
    }

    /// Seconds, counting a running timer up to `now`.
    public func duration(now: Date) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start))
    }
}
