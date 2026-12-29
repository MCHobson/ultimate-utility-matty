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
            // One-off tasks count once; each completion of a repeating task counts.
            let tasks = graph.allTasks(under: goal.id)
            let oneOff = tasks.filter { !$0.isRecurring }
            let repeats = tasks.filter(\.isRecurring).reduce(0) { $0 + $1.completionDates.count }
            let done = Double(oneOff.filter(\.isCompleted).count + repeats)
            return .ratio(done, of: goal.targetValue ?? Double(oneOff.count + repeats))

        case .numeric:
            let total = graph.entries(of: goal.id).reduce(0) { $0 + $1.value }
            return .ratio(total, of: goal.targetValue ?? 0)

        case .targetValue:
            return targetValueProgress(goal, entries: graph.entries(of: goal.id))

        case .frequency:
            let interval = currentPeriod(goal.frequencyPeriod, context: context)
            let count = graph.allTasks(under: goal.id)
                .flatMap(\.completionDates)
                .filter { interval.contains($0) }
                .count
            // Entries count once each (workouts from Health).
            let entries = graph.entries(of: goal.id).filter { interval.contains($0.date) }.count
            return .ratio(Double(count + entries), of: goal.targetValue ?? 1)

        case .duration:
            // Logged time plus entries in hours (workout minutes from Health).
            let hours = loggedSeconds(under: goal.id, in: graph, now: context.now) / 3600
                + graph.entries(of: goal.id).reduce(0) { $0 + $1.value }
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
            // Rule g: how consistently linked tasks are kept. Repeating tasks use
            // every settled occurrence (done before the next came due); one-off
            // tasks count once done, or once their due day has passed.
            var kept = 0, counted = 0
            for task in graph.allTasks(under: goal.id) {
                if let recurrence = task.recurrence {
                    for record in HabitEngine.outcomes(recurrence, hasDueTime: task.hasDueTime, context: context) {
                        if record.outcome == .done { kept += 1; counted += 1 }
                        if record.outcome == .missed { counted += 1 }
                    }
                } else if let dueDate = task.dueDate {
                    let dueEnd = context.calendar.date(byAdding: .day, value: 1, to: context.calendar.startOfDay(for: dueDate)) ?? dueDate
                    if let completedAt = task.completedAt {
                        counted += 1
                        if completedAt < dueEnd { kept += 1 }
                    } else if dueEnd <= context.now {
                        counted += 1
                    }
                }
            }
            let rate = counted == 0 ? 0 : Double(kept) / Double(counted)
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
        // Repeating tasks never finish, so they don't count toward a milestone.
        let tasks = graph.tasks(ofMilestone: milestone.id).filter { !$0.isRecurring }
        let goals = graph.childGoals(ofMilestone: milestone.id)
        var parts = tasks.map { $0.isCompleted ? 1.0 : 0.0 }
        for goal in goals {
            parts.append(progress(of: goal.id, in: graph, context: context, visiting: &visiting).fraction)
        }
        let done = parts.filter { $0 >= 1 }.count
        if let goal = graph.goals[milestone.goalID],
           let checkpoint = checkpoint(of: milestone, goal: goal, entries: graph.entries(of: goal.id)) {
            // A value milestone completes when the log reaches it; what's
            // inside it supports the work but doesn't decide it.
            let complete = milestone.completedAt != nil || checkpoint.isReached
            return MilestoneProgress(fraction: complete ? 1 : checkpoint.fraction, doneItems: done,
                                     totalItems: parts.count, isComplete: complete)
        }
        let fraction = parts.isEmpty ? 0 : parts.reduce(0, +) / Double(parts.count)
        let complete = milestone.completedAt != nil || (milestone.autoComplete && !parts.isEmpty && done == parts.count)
        return MilestoneProgress(fraction: complete ? 1 : fraction, doneItems: done, totalItems: parts.count, isComplete: complete)
    }

    /// Where a value milestone stands against the goal's log.
    ///
    /// Value milestones are live: one checks when the value reaches it and
    /// un-checks when the value moves back past it by more than the goal's
    /// grace. Within the grace it stays checked, and `over` says by how much
    /// the latest value is on the wrong side.
    public struct Checkpoint: Equatable, Sendable {
        /// Checked now.
        public var isReached: Bool
        /// When the current (or, if un-checked, the last) reaching began.
        public var reachedAt: Date?
        /// From the goal's start toward this milestone, 0...1.
        public var fraction: Double
        /// Still to go from the latest value (0 once there).
        public var remaining: Double
        /// How far the latest value is on the wrong side of a milestone that
        /// was reached (0 when it isn't, or was never reached).
        public var over: Double
        /// Losing toward the milestone (weight) rather than gaining (savings).
        public var goingDown: Bool
    }

    /// nil unless the milestone has a value and its goal is target-value
    /// (latest reading, either direction) or numeric (running total).
    public static func checkpoint(of milestone: MilestoneSnapshot, goal: GoalSnapshot,
                                  entries: [ProgressEntrySnapshot]) -> Checkpoint? {
        guard let value = milestone.checkpointValue else { return nil }
        let log = entries.sorted { $0.date < $1.date }
        let goingDown: Bool
        let start: Double
        // The series the milestone is checked against: each reading, or the
        // running total.
        var series: [(date: Date, value: Double)] = []
        switch goal.measurement {
        case .targetValue:
            start = goal.startValue ?? log.first?.value ?? value
            // Losing when the goal's target (or, without one, this value) is
            // below the start.
            goingDown = (goal.targetValue ?? value) < start
            series = log.map { ($0.date, $0.value) }
        case .numeric:
            start = 0
            goingDown = false
            var total = 0.0
            for entry in log {
                total += entry.value
                series.append((entry.date, total))
            }
        default:
            return nil
        }

        let grace = goal.milestoneGrace
        var isReached = false
        var reachedAt: Date?
        for point in series {
            let there = goingDown ? point.value <= value : point.value >= value
            let pastGrace = goingDown ? point.value > value + grace : point.value < value - grace
            if there, !isReached {
                isReached = true
                reachedAt = point.date
            } else if isReached, pastGrace {
                isReached = false
            }
        }
        let current = series.last?.value ?? start
        let distance = start - value
        let fraction = distance == 0 ? 1 : min(max((start - current) / distance, 0), 1)
        let remaining = max(goingDown ? current - value : value - current, 0)
        let over = reachedAt == nil ? 0 : remaining
        return Checkpoint(isReached: isReached, reachedAt: reachedAt, fraction: isReached ? 1 : fraction,
                          remaining: remaining, over: over, goingDown: goingDown)
    }

    /// The first value milestone (in order) not yet complete: "next: 195 lbs".
    public static func nextCheckpoint(of goalID: UUID, in graph: GoalGraph, context: DateContext) -> MilestoneSnapshot? {
        graph.milestones(of: goalID)
            .filter { $0.checkpointValue != nil }
            .first { !progress(of: $0, in: graph, context: context).isComplete }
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
