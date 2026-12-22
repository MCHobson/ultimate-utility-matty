import Foundation

/// A goal's progress, always calculated from the logs and never stored.
public struct GoalProgress: Equatable, Sendable {
    /// 0...1, clamped.
    public var fraction: Double
    /// In the goal's own unit: tasks done, $ saved, current lbs, times this
    /// period, hours, milestones done (weighted), on-time %.
    public var current: Double
    public var target: Double
    public var isComplete: Bool

    public init(fraction: Double, current: Double, target: Double, isComplete: Bool) {
        self.fraction = fraction
        self.current = current
        self.target = target
        self.isComplete = isComplete
    }

    static func ratio(_ current: Double, of target: Double) -> GoalProgress {
        let fraction = target > 0 ? min(max(current / target, 0), 1) : 0
        return GoalProgress(fraction: fraction, current: current, target: target, isComplete: target > 0 && current >= target)
    }
}

public enum ProgressEngine {
    // MARK: Goals

    public static func progress(of goalID: UUID, in graph: GoalGraph, context: DateContext) -> GoalProgress {
        var visiting = Set<UUID>()
        return progress(of: goalID, in: graph, context: context, visiting: &visiting)
    }

    private static func progress(
        of goalID: UUID,
        in graph: GoalGraph,
        context: DateContext,
        visiting: inout Set<UUID>
    ) -> GoalProgress {
        guard let goal = graph.goals[goalID], visiting.insert(goalID).inserted else {
            return GoalProgress(fraction: 0, current: 0, target: 0, isComplete: false)
        }
        defer { visiting.remove(goalID) }

        // Marked done by hand: complete whatever the numbers say.
        if goal.status == .completed {
            var result = computed(goal, graph: graph, context: context, visiting: &visiting)
            result.fraction = 1
            result.isComplete = true
            return result
        }
        return computed(goal, graph: graph, context: context, visiting: &visiting)
    }

    private static func computed(
        _ goal: GoalSnapshot,
        graph: GoalGraph,
        context: DateContext,
        visiting: inout Set<UUID>
    ) -> GoalProgress {
        switch goal.measurement {
        case .taskBased:
            let tasks = graph.allTasks(under: goal.id)
            let done = Double(tasks.filter(\.isCompleted).count)
            return .ratio(done, of: goal.targetValue ?? Double(tasks.count))

        case .numeric:
            let total = graph.entries(of: goal.id).reduce(0) { $0 + $1.value }
            return .ratio(total, of: goal.targetValue ?? 0)

        case .targetValue:
            return targetValueProgress(goal, entries: graph.entries(of: goal.id))

        case .frequency:
            let interval = currentPeriod(goal.frequencyPeriod, context: context)
            let count = graph.allTasks(under: goal.id).filter { task in
                guard let completedAt = task.completedAt else { return false }
                return interval.contains(completedAt)
            }.count
            return .ratio(Double(count), of: goal.targetValue ?? 1)

        case .duration:
            let hours = loggedSeconds(under: goal.id, in: graph, now: context.now) / 3600
            return .ratio(hours, of: goal.targetValue ?? 0)

        case .milestoneBased:
            // Weighted by milestone. Milestones that complete automatically give
            // partial credit for the work inside them; ones the user marks by
            // hand count only once marked.
            let milestones = graph.milestones(of: goal.id)
            let totalWeight = milestones.reduce(0) { $0 + max($1.weight, 0) }
            var earnedWeight = 0.0
            var completeCount = 0
            for milestone in milestones {
                let result = milestoneProgress(milestone, in: graph, context: context, visiting: &visiting)
                if result.isComplete { completeCount += 1 }
                let credit = result.isComplete ? 1 : (milestone.autoComplete ? min(result.fraction, 1) : 0)
                earnedWeight += max(milestone.weight, 0) * credit
            }
            let allDone = !milestones.isEmpty && completeCount == milestones.count
            let fraction = totalWeight > 0 ? earnedWeight / totalWeight : 0
            return GoalProgress(
                fraction: allDone ? 1 : min(fraction, 0.999),
                current: Double(completeCount),
                target: Double(milestones.count),
                isComplete: allDone
            )

        case .habitBased:
            // On-time completion rate of linked tasks that were due by now.
            // Phase 4 extends this to every occurrence of recurring tasks.
            let due = graph.allTasks(under: goal.id).filter { task in
                guard let dueDate = task.dueDate else { return false }
                return context.calendar.startOfDay(for: dueDate) <= context.startOfToday
            }
            let onTime = due.filter { task in
                guard let completedAt = task.completedAt, let dueDate = task.dueDate else { return false }
                let dueEnd = context.calendar.date(byAdding: .day, value: 1, to: context.calendar.startOfDay(for: dueDate)) ?? dueDate
                return completedAt < dueEnd
            }
            let rate = due.isEmpty ? 0 : Double(onTime.count) / Double(due.count)
            let target = (goal.targetValue ?? 100) / 100
            let fraction = target > 0 ? min(rate / target, 1) : 0
            return GoalProgress(fraction: fraction, current: rate * 100, target: target * 100, isComplete: false)
        }
    }

    private static func targetValueProgress(_ goal: GoalSnapshot, entries: [ProgressEntrySnapshot]) -> GoalProgress {
        guard let target = goal.targetValue else { return GoalProgress(fraction: 0, current: 0, target: 0, isComplete: false) }
        let start = goal.startValue ?? entries.first?.value ?? target
        guard let latest = entries.last?.value else {
            return GoalProgress(fraction: 0, current: start, target: target, isComplete: false)
        }
        let distance = start - target
        guard distance != 0 else { return GoalProgress(fraction: 1, current: latest, target: target, isComplete: true) }
        // Works for losing (200 → 185) and gaining (60 → 100).
        let fraction = min(max((start - latest) / distance, 0), 1)
        return GoalProgress(fraction: fraction, current: latest, target: target, isComplete: fraction >= 1)
    }

    /// Seconds logged on the goal, its short-term goals, and all their tasks.
    public static func loggedSeconds(under goalID: UUID, in graph: GoalGraph, now: Date) -> TimeInterval {
        let goalIDs = Set([goalID] + graph.descendantGoals(of: goalID).map(\.id))
        let taskIDs = Set(graph.allTasks(under: goalID).map(\.id))
        return graph.timeEntries.reduce(0) { total, entry in
            let counts = (entry.goalID.map(goalIDs.contains) ?? false) || (entry.taskID.map(taskIDs.contains) ?? false)
            return counts ? total + entry.duration(now: now) : total
        }
    }

    static func currentPeriod(_ period: FrequencyPeriod, context: DateContext) -> DateInterval {
        let component: Calendar.Component = period == .week ? .weekOfYear : .month
        return context.calendar.dateInterval(of: component, for: context.now)
            ?? DateInterval(start: context.startOfToday, duration: 86_400)
    }

    // MARK: Milestones

    /// What a milestone holds: its tasks and the short-term goals under it.
    public struct MilestoneProgress: Equatable, Sendable {
        public var fraction: Double
        public var doneItems: Int
        public var totalItems: Int
        public var isComplete: Bool
    }

    public static func progress(of milestone: MilestoneSnapshot, in graph: GoalGraph, context: DateContext) -> MilestoneProgress {
        var visiting = Set<UUID>()
        return milestoneProgress(milestone, in: graph, context: context, visiting: &visiting)
    }

    private static func milestoneProgress(
        _ milestone: MilestoneSnapshot,
        in graph: GoalGraph,
        context: DateContext,
        visiting: inout Set<UUID>
    ) -> MilestoneProgress {
        let tasks = graph.tasks(ofMilestone: milestone.id)
        let goals = graph.childGoals(ofMilestone: milestone.id)
        var parts = tasks.map { $0.isCompleted ? 1.0 : 0.0 }
        for goal in goals {
            parts.append(progress(of: goal.id, in: graph, context: context, visiting: &visiting).fraction)
        }
        let done = parts.filter { $0 >= 1 }.count
        let fraction = parts.isEmpty ? 0 : parts.reduce(0, +) / Double(parts.count)
        let complete = milestone.completedAt != nil || (milestone.autoComplete && !parts.isEmpty && done == parts.count)
        return MilestoneProgress(fraction: complete ? 1 : fraction, doneItems: done, totalItems: parts.count, isComplete: complete)
    }

    // MARK: Pace

    /// Compares progress with where a straight line from start to due date
    /// says it should be. Within ±10 points counts as on track.
    public static func pace(of goal: GoalSnapshot, progress: GoalProgress, context: DateContext, tolerance: Double = 0.10) -> GoalPace {
        if progress.isComplete { return .ahead }
        guard let dueDate = goal.dueDate, dueDate > goal.startDate else { return .onTrack }
        let elapsed = context.now.timeIntervalSince(goal.startDate) / dueDate.timeIntervalSince(goal.startDate)
        let expected = min(max(elapsed, 0), 1)
        if progress.fraction >= expected + tolerance { return .ahead }
        if progress.fraction < expected - tolerance { return .behind }
        return .onTrack
    }
}
