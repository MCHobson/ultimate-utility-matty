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
            parentMilestoneID: parentMilestone?.id,
            milestoneGrace: milestoneGrace
        )
    }

    var healthMetric: HealthMetric? {
        get { healthMetricRaw.flatMap(HealthMetric.init(rawValue:)) }
        set { healthMetricRaw = newValue?.rawValue }
    }

    var workoutSource: WorkoutSource? {
        healthMetricRaw.flatMap(WorkoutSource.init(rawValue:))
    }

    /// "Health: Weight", "Health: Running (distance)"…
    var healthSourceTitle: String? {
        if let metric = healthMetric { return "from Health: \(metric.title)" }
        guard let source = workoutSource else { return nil }
        let type = workoutFilter.isEmpty ? "all workouts" : workoutFilter
        switch source {
        case .workoutCount: return "from Health: \(type)"
        case .workoutMinutes: return "from Health: \(type), minutes"
        case .workoutDistance: return "from Health: \(type), distance"
        }
    }
}

extension Milestone {
    var isCompletedByHand: Bool { completedAt != nil }

    /// Whether this milestone can complete at a value: its goal is
    /// target-value or numeric.
    var supportsCheckpoint: Bool {
        goal?.measurement == .targetValue || goal?.measurement == .numeric
    }

    func checkpointStatus(in graph: GoalGraph) -> ProgressEngine.Checkpoint? {
        guard let goal, let snapshot, let graphGoal = graph.goals[goal.id] else { return nil }
        return ProgressEngine.checkpoint(of: snapshot, goal: graphGoal, entries: graph.entries(of: goal.id))
    }

    /// "Reached Nov 17", "Reached Nov 17 · now 2 lbs over", or "6 lbs to go"
    /// (nil for a plain milestone).
    func checkpointText(in graph: GoalGraph) -> String? {
        guard let goal, let status = checkpointStatus(in: graph) else { return nil }
        if let reached = status.reachedAt {
            var text = "Reached \(reached.formatted(date: .abbreviated, time: .omitted))"
            if status.over > 0 {
                text += " · now \(GoalSummaryText.formatted(status.over, unit: goal.unit)) \(status.goingDown ? "over" : "short")"
            }
            return text
        }
        return "\(GoalSummaryText.formatted(status.remaining, unit: goal.unit)) to go"
    }

    /// Reached once but now on the wrong side (shown in orange).
    func hasSlipped(in graph: GoalGraph) -> Bool {
        (checkpointStatus(in: graph)?.over ?? 0) > 0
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
    var health: [HealthSample] = []
    var workouts: [Workout] = []

    func build() -> GoalGraph {
        GoalGraph(
            goals: goals.map(\.snapshot),
            milestones: milestones.compactMap(\.snapshot),
            tasks: tasks.map(\.snapshot),
            entries: manualEntries() + healthEntries() + workoutEntries(),
            timeEntries: timeEntries.map(\.snapshot)
        )
    }

    private func manualEntries() -> [ProgressEntrySnapshot] {
        var shadowed = Set<UUID>()
        for goal in goals where goal.healthMetric != nil {
            shadowed.formUnion(Self.manualEntriesShadowed(for: goal, by: health))
        }
        return entries.filter { !shadowed.contains($0.id) }.compactMap(\.snapshot)
    }

    /// Goals tracked from Health get one entry per day of that metric. On a
    /// day with Health data, an entry logged by hand is replaced by it.
    private func healthEntries() -> [ProgressEntrySnapshot] {
        let linked = goals.filter { $0.healthMetric != nil }
        guard !linked.isEmpty else { return [] }
        let byMetric = Dictionary(grouping: health, by: \.metricRaw)
        return linked.flatMap { goal -> [ProgressEntrySnapshot] in
            let samples = byMetric[goal.healthMetricRaw ?? ""] ?? []
            // A running-total goal counts from its start; a value goal uses
            // the latest reading, however old.
            let counted = goal.measurement == .numeric
                ? samples.filter { $0.date >= Calendar.current.startOfDay(for: goal.startDate) }
                : samples
            return counted.map { ProgressEntrySnapshot(id: $0.id, goalID: goal.id, date: $0.date, value: $0.value) }
        }
    }

    /// Goals following workouts get one entry per matching workout since the
    /// goal's start: 1 (count), its minutes (hours for a time goal) or km.
    private func workoutEntries() -> [ProgressEntrySnapshot] {
        let linked = goals.filter { $0.workoutSource != nil }
        guard !linked.isEmpty else { return [] }
        let points = workouts.map { ($0.id, $0.point) }
        return linked.flatMap { goal -> [ProgressEntrySnapshot] in
            guard let source = goal.workoutSource else { return [] }
            let since = Calendar.current.startOfDay(for: goal.startDate)
            return points.compactMap { id, point in
                guard point.start >= since, WorkoutFilter.matches(point.type, filter: goal.workoutFilter),
                      var value = source.value(of: point) else { return nil }
                if source == .workoutMinutes && goal.measurement == .duration { value /= 60 }
                return ProgressEntrySnapshot(id: id, goalID: goal.id, date: point.start, value: value)
            }
        }
    }

    /// Hand-logged entries hidden by Health data on the same day.
    static func manualEntriesShadowed(for goal: Goal, by health: [HealthSample]) -> Set<UUID> {
        guard let metric = goal.healthMetricRaw else { return [] }
        let days = Set(health.filter { $0.metricRaw == metric }.map(\.day))
        return Set((goal.entries ?? []).filter { days.contains(Calendar.current.startOfDay(for: $0.date)) }.map(\.id))
    }
}
