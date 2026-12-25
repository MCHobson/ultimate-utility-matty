import Foundation
import TrackerCore

extension Goal {
    var horizon: GoalHorizon {
        get { GoalHorizon(rawValue: horizonRaw) ?? .longTerm }
        set { horizonRaw = newValue.rawValue }
    }

    var measurement: GoalMeasurement {
        get { GoalMeasurement(rawValue: measurementRaw) ?? .milestoneBased }
        set { measurementRaw = newValue.rawValue }
    }

    var frequencyPeriod: FrequencyPeriod {
        get { FrequencyPeriod(rawValue: frequencyPeriodRaw) ?? .week }
        set { frequencyPeriodRaw = newValue.rawValue }
    }

    var status: GoalStatus {
        get { GoalStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var sortedMilestones: [Milestone] {
        (milestones ?? []).sorted { ($0.order, $0.title) < ($1.order, $1.title) }
    }

    /// Where this goal sits, e.g. "Get AWS certified › Finish course".
    var parentPath: String? {
        if let milestone = parentMilestone {
            return [milestone.goal?.title, milestone.title].compactMap { $0 }.joined(separator: " › ")
        }
        return parentGoal?.title
    }

    var snapshot: GoalSnapshot {
        GoalSnapshot(
            id: id,
            title: title,
            horizon: horizon,
            measurement: measurement,
            targetValue: targetValue,
            startValue: startValue,
            frequencyPeriod: frequencyPeriod,
            startDate: startDate,
            dueDate: dueDate,
            status: status,
            parentGoalID: parentGoal?.id,
            parentMilestoneID: parentMilestone?.id
        )
    }
}

extension Milestone {
    var isCompletedByHand: Bool { completedAt != nil }

    /// Whether this milestone can complete at a value: its goal is
    /// target-value or numeric.
    var supportsCheckpoint: Bool {
        goal?.measurement == .targetValue || goal?.measurement == .numeric
    }

    /// "Reached Nov 17", or "At 200 lbs · 6 lbs to go" (nil for a plain milestone).
    func checkpointText(in graph: GoalGraph) -> String? {
        guard let goal, let snapshot, let value = checkpointValue,
              let status = ProgressEngine.checkpoint(of: snapshot, goal: goal.snapshot, entries: graph.entries(of: goal.id))
        else { return nil }
        if let reached = status.reachedAt {
            return "Reached \(reached.formatted(date: .abbreviated, time: .omitted))"
        }
        let at = GoalSummaryText.formatted(value, unit: goal.unit)
        return "At \(at) · \(GoalSummaryText.formatted(status.remaining, unit: goal.unit)) to go"
    }

    var snapshot: MilestoneSnapshot? {
        guard let goal else { return nil }
        return MilestoneSnapshot(
            id: id,
            goalID: goal.id,
            title: title,
            dueDate: dueDate,
            completedAt: completedAt,
            autoComplete: autoComplete,
            weight: weight,
            order: order
        ,
            checkpointValue: checkpointValue
        )
    }
}

extension ProgressEntry {
    var snapshot: ProgressEntrySnapshot? {
        guard let goal else { return nil }
        return ProgressEntrySnapshot(id: id, goalID: goal.id, date: date, value: value)
    }
}

extension TimeEntry {
    var snapshot: TimeEntrySnapshot {
        TimeEntrySnapshot(id: id, taskID: task?.id, goalID: goal?.id, start: start, end: end)
    }
}

/// Builds the engine's view of all goal data from the stored models.
struct GoalGraphBuilder {
    let goals: [Goal]
    let milestones: [Milestone]
    let tasks: [TaskItem]
    let entries: [ProgressEntry]
    let timeEntries: [TimeEntry]

    func build() -> GoalGraph {
        GoalGraph(
            goals: goals.map(\.snapshot),
            milestones: milestones.compactMap(\.snapshot),
            tasks: tasks.map(\.snapshot),
            entries: entries.compactMap(\.snapshot),
            timeEntries: timeEntries.map(\.snapshot)
        )
    }
}
