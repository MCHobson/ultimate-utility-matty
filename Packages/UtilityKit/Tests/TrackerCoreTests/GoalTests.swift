import Foundation
import Testing
@testable import TrackerCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    calendar.firstWeekday = 1 // Sunday
    return calendar
}()

private func date(_ day: Int, _ hour: Int = 12, month: Int = 12, year: Int = 2026) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

/// Monday 2026-12-21, noon, New York.
private let context = DateContext(calendar: calendar, now: date(21))

private func progress(_ goal: GoalSnapshot, _ graph: GoalGraph) -> GoalProgress {
    ProgressEngine.progress(of: goal.id, in: graph, context: context)
}

@Suite struct GoalTypeTests {
    @Test func taskBasedCountsTasksAgainstTargetOrAllLinked() {
        let goal = GoalSnapshot(title: "20 assignments", horizon: .shortTerm, measurement: .taskBased, targetValue: 20, startDate: date(1))
        let tasks = (0..<5).map { TaskSnapshot(title: "A\($0)", completedAt: $0 < 4 ? date(10) : nil, goalID: goal.id) }
        #expect(progress(goal, GoalGraph(goals: [goal], tasks: tasks)) == GoalProgress(fraction: 0.2, current: 4, target: 20, isComplete: false))

        var noTarget = goal
        noTarget.targetValue = nil
        #expect(progress(noTarget, GoalGraph(goals: [noTarget], tasks: tasks)).fraction == 0.8)
    }

    @Test func numericSumsEntries() {
        let goal = GoalSnapshot(title: "Save $100", horizon: .shortTerm, measurement: .numeric, targetValue: 100, startDate: date(1))
        let entries = [10.0, 10, 20, 30].enumerated().map { ProgressEntrySnapshot(goalID: goal.id, date: date(1 + $0), value: $1) }
        let result = progress(goal, GoalGraph(goals: [goal], entries: entries))
        #expect(result.current == 70)
        #expect(result.fraction == 0.7)
        #expect(!result.isComplete)
    }

    @Test func targetValueWorksDownAndUp() {
        let lose = GoalSnapshot(title: "Reach 185", horizon: .longTerm, measurement: .targetValue, targetValue: 185, startValue: 200, startDate: date(1))
        let weighIns = [ProgressEntrySnapshot(goalID: lose.id, date: date(5), value: 196),
                        ProgressEntrySnapshot(goalID: lose.id, date: date(15), value: 191)]
        let down = progress(lose, GoalGraph(goals: [lose], entries: weighIns))
        #expect(down.current == 191)
        #expect(abs(down.fraction - 0.6) < 0.0001)

        let gain = GoalSnapshot(title: "Bench 100", horizon: .longTerm, measurement: .targetValue, targetValue: 100, startValue: 60, startDate: date(1))
        let lifts = [ProgressEntrySnapshot(goalID: gain.id, date: date(9), value: 110)]
        #expect(progress(gain, GoalGraph(goals: [gain], entries: lifts)) == GoalProgress(fraction: 1, current: 110, target: 100, isComplete: true))

        let wrongWay = [ProgressEntrySnapshot(goalID: lose.id, date: date(5), value: 205)]
        #expect(progress(lose, GoalGraph(goals: [lose], entries: wrongWay)).fraction == 0)
    }

    @Test func frequencyCountsOnlyThisWeek() {
        let goal = GoalSnapshot(title: "Exercise 3x/week", horizon: .shortTerm, measurement: .frequency, targetValue: 3, startDate: date(1))
        let tasks = [
            TaskSnapshot(title: "Sun run", completedAt: date(20, 8), goalID: goal.id),   // this week (Sun 20th)
            TaskSnapshot(title: "Mon gym", completedAt: date(21, 7), goalID: goal.id),   // this week
            TaskSnapshot(title: "Sat swim", completedAt: date(19, 9), goalID: goal.id),  // last week
            TaskSnapshot(title: "Open", goalID: goal.id),
        ]
        let result = progress(goal, GoalGraph(goals: [goal], tasks: tasks))
        #expect(result.current == 2)
        #expect(!result.isComplete)
    }

    @Test func durationAddsTimeOnGoalAndItsTasks() {
        let goal = GoalSnapshot(title: "Study 100h", horizon: .longTerm, measurement: .duration, targetValue: 100, startDate: date(1))
        let task = TaskSnapshot(title: "Module 1", goalID: goal.id)
        let other = TaskSnapshot(title: "Unrelated")
        let time = [
            TimeEntrySnapshot(taskID: task.id, start: date(2, 9), end: date(2, 11)),        // 2h
            TimeEntrySnapshot(goalID: goal.id, start: date(3, 9), end: date(3, 12)),        // 3h manual
            TimeEntrySnapshot(taskID: other.id, start: date(4, 9), end: date(4, 18)),       // not counted
            TimeEntrySnapshot(taskID: task.id, start: date(21, 11), end: nil),              // running 1h
        ]
        let result = progress(goal, GoalGraph(goals: [goal], tasks: [task, other], timeEntries: time))
        #expect(result.current == 6)
        #expect(result.fraction == 0.06)
    }

    @Test func habitBasedIsOnTimeRate() {
        let goal = GoalSnapshot(title: "Read daily", horizon: .shortTerm, measurement: .habitBased, targetValue: 80, startDate: date(1))
        let tasks = [
            TaskSnapshot(title: "Fri", dueDate: date(18), completedAt: date(18, 21), goalID: goal.id),  // on time
            TaskSnapshot(title: "Sat", dueDate: date(19), completedAt: date(20, 9), goalID: goal.id),   // late
            TaskSnapshot(title: "Sun", dueDate: date(20), completedAt: date(20, 22), goalID: goal.id),  // on time
            TaskSnapshot(title: "Mon", dueDate: date(21), completedAt: date(21, 8), goalID: goal.id),   // on time
            TaskSnapshot(title: "Tue", dueDate: date(22), goalID: goal.id),                             // not due yet
        ]
        let result = progress(goal, GoalGraph(goals: [goal], tasks: tasks))
        #expect(result.current == 75)
        #expect(abs(result.fraction - 0.75 / 0.8) < 0.0001)
    }

    @Test func markedCompletedIsComplete() {
        let goal = GoalSnapshot(title: "Done by hand", horizon: .shortTerm, measurement: .numeric, targetValue: 100, startDate: date(1), status: .completed)
        #expect(progress(goal, GoalGraph(goals: [goal])).isComplete)
        #expect(progress(goal, GoalGraph(goals: [goal])).fraction == 1)
    }
}

/// long-term → milestones → short-term → tasks, the user's AWS example.
@Suite struct HierarchyRollUpTests {
    let aws = GoalSnapshot(title: "Get AWS certified", horizon: .longTerm, measurement: .milestoneBased, startDate: date(1), dueDate: date(31))
    var course: MilestoneSnapshot { MilestoneSnapshot(goalID: aws.id, title: "Finish course", order: 0) }
    var practice: MilestoneSnapshot { MilestoneSnapshot(goalID: aws.id, title: "Pass practice exams", order: 1) }
    var exam: MilestoneSnapshot { MilestoneSnapshot(goalID: aws.id, title: "Pass real exam", order: 2) }

    @Test func progressRollsUpFromTasksToLongTermGoal() {
        let course = self.course, practice = self.practice, exam = self.exam
        let modules = GoalSnapshot(title: "Finish 4 modules", horizon: .shortTerm, measurement: .taskBased,
                                   startDate: date(1), parentMilestoneID: course.id)
        let tasks = [
            TaskSnapshot(title: "Module 1", completedAt: date(3), goalID: modules.id),
            TaskSnapshot(title: "Module 2", completedAt: date(8), goalID: modules.id),
            TaskSnapshot(title: "Module 3", completedAt: date(12), goalID: modules.id),
            TaskSnapshot(title: "Module 4", completedAt: date(18), goalID: modules.id),
            TaskSnapshot(title: "Practice test A", completedAt: date(20), milestoneID: practice.id),
            TaskSnapshot(title: "Practice test B", milestoneID: practice.id),
            TaskSnapshot(title: "Book exam", milestoneID: exam.id),
        ]
        let graph = GoalGraph(goals: [aws, modules], milestones: [course, practice, exam], tasks: tasks)

        #expect(progress(modules, graph).isComplete)
        #expect(ProgressEngine.progress(of: course, in: graph, context: context).isComplete, "auto-completes when its short-term goal is done")
        #expect(ProgressEngine.progress(of: practice, in: graph, context: context).fraction == 0.5)

        let top = progress(aws, graph)
        #expect(top.current == 1)
        #expect(top.target == 3)
        // Course done (1) + practice half done (0.5) + exam (0), equal weights.
        #expect(abs(top.fraction - 0.5) < 0.0001)
        #expect(!top.isComplete)
    }

    @Test func manualMilestoneAndWeights() {
        var course = self.course, exam = self.exam
        course.autoComplete = false
        course.weight = 1
        exam.weight = 3
        exam.completedAt = date(20)
        let tasks = [TaskSnapshot(title: "Module 1", completedAt: date(3), milestoneID: course.id)]
        let graph = GoalGraph(goals: [aws], milestones: [course, exam], tasks: tasks)
        // Course isn't auto-completed even though its only task is done.
        #expect(!ProgressEngine.progress(of: course, in: graph, context: context).isComplete)
        #expect(progress(aws, graph).fraction == 0.75)
    }

    @Test func emptyMilestoneNeverAutoCompletes() {
        let graph = GoalGraph(goals: [aws], milestones: [course])
        #expect(!ProgressEngine.progress(of: course, in: graph, context: context).isComplete)
        #expect(progress(aws, graph).fraction == 0)
    }

    @Test func taskBasedLongTermGoalCountsEveryLevel() {
        let goal = GoalSnapshot(title: "Ship it", horizon: .longTerm, measurement: .taskBased, startDate: date(1))
        let milestone = MilestoneSnapshot(goalID: goal.id, title: "Beta")
        let child = GoalSnapshot(title: "Docs", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: goal.id)
        let tasks = [
            TaskSnapshot(title: "Direct", completedAt: date(2), goalID: goal.id),
            TaskSnapshot(title: "On milestone", milestoneID: milestone.id),
            TaskSnapshot(title: "On child", completedAt: date(2), goalID: child.id),
            TaskSnapshot(title: "Unlinked", completedAt: date(2)),
        ]
        let result = progress(goal, GoalGraph(goals: [goal, child], milestones: [milestone], tasks: tasks))
        #expect(result.current == 2)
        #expect(result.target == 3)
    }

    @Test func cyclicBadDataDoesNotHang() {
        let a = UUID(), b = UUID()
        let goalA = GoalSnapshot(id: a, title: "A", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: b)
        let goalB = GoalSnapshot(id: b, title: "B", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: a)
        _ = progress(goalA, GoalGraph(goals: [goalA, goalB]))
    }
}

@Suite struct HierarchyRuleTests {
    let longTerm = GoalSnapshot(title: "Long", horizon: .longTerm, measurement: .milestoneBased, startDate: date(1))

    @Test func shortTermUnderLongTermOrItsMilestone() {
        let milestone = MilestoneSnapshot(goalID: longTerm.id, title: "M")
        let graph = GoalGraph(goals: [longTerm], milestones: [milestone])
        let underGoal = GoalSnapshot(title: "S", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: longTerm.id)
        let underMilestone = GoalSnapshot(title: "S", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentMilestoneID: milestone.id)
        let standalone = GoalSnapshot(title: "S", horizon: .shortTerm, measurement: .taskBased, startDate: date(1))
        #expect(GoalHierarchy.validate(underGoal, in: graph) == nil)
        #expect(GoalHierarchy.validate(underMilestone, in: graph) == nil)
        #expect(GoalHierarchy.validate(standalone, in: graph) == nil)
    }

    @Test func rejectsInvalidPlacements() {
        let shortParent = GoalSnapshot(title: "Short", horizon: .shortTerm, measurement: .taskBased, startDate: date(1))
        let graph = GoalGraph(goals: [longTerm, shortParent])
        let nested = GoalSnapshot(title: "Nested", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: shortParent.id)
        var longWithParent = longTerm
        longWithParent.parentGoalID = shortParent.id
        let orphan = GoalSnapshot(title: "Orphan", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentMilestoneID: UUID())
        let both = GoalSnapshot(title: "Both", horizon: .shortTerm, measurement: .taskBased, startDate: date(1), parentGoalID: longTerm.id, parentMilestoneID: UUID())

        #expect(GoalHierarchy.validate(nested, in: graph) == .parentMustBeLongTermGoal)
        #expect(GoalHierarchy.validate(longWithParent, in: graph) == .longTermGoalCannotHaveParent)
        #expect(GoalHierarchy.validate(orphan, in: graph) == .parentNotFound)
        #expect(GoalHierarchy.validate(both, in: graph) == .bothGoalAndMilestoneParent)
        #expect(GoalHierarchy.validate(TaskSnapshot(title: "t", goalID: UUID(), milestoneID: UUID())) == .taskLinkedToGoalAndMilestone)
    }
}

@Suite struct PaceTests {
    // Dec 1 → Dec 31: on Dec 21 noon about 2/3 of the time has passed.
    let goal = GoalSnapshot(title: "G", horizon: .longTerm, measurement: .numeric, targetValue: 100, startDate: date(1), dueDate: date(31))

    private func pace(_ fraction: Double) -> GoalPace {
        ProgressEngine.pace(of: goal, progress: GoalProgress(fraction: fraction, current: 0, target: 100, isComplete: fraction >= 1), context: context)
    }

    @Test func comparesWithStraightLine() {
        #expect(pace(0.9) == .ahead)
        #expect(pace(0.65) == .onTrack)
        #expect(pace(0.3) == .behind)
        #expect(pace(1) == .ahead)
    }

    @Test func noDueDateIsOnTrack() {
        var open = goal
        open.dueDate = nil
        #expect(ProgressEngine.pace(of: open, progress: GoalProgress(fraction: 0, current: 0, target: 1, isComplete: false), context: context) == .onTrack)
    }
}

@Suite struct RecurringGoalTests {
    // A daily task since Dec 14, done every day except Dec 18. Now = Dec 21 noon.
    var readDaily: TaskSnapshot {
        let anchor = date(14, 0)
        let done = [14, 15, 16, 17, 19, 20].map { CompletionSnapshot(occurrenceDate: date($0, 0), completedAt: date($0, 21)) }
        return TaskSnapshot(title: "Read 20 pages", dueDate: date(21, 0),
                            recurrence: RecurrenceInfo(rule: RecurrenceRule(frequency: .daily), anchor: anchor, completions: done))
    }

    @Test func habitBasedUsesEveryOccurrence() {
        let goal = GoalSnapshot(title: "Read every day", horizon: .shortTerm, measurement: .habitBased, targetValue: 80, startDate: date(14))
        var task = readDaily
        task.goalID = goal.id
        let result = progress(goal, GoalGraph(goals: [goal], tasks: [task]))
        // 7 settled occurrences (14th–20th), 6 kept; today's is still open.
        #expect(abs(result.current - 600.0 / 7) < 0.01)
        #expect(result.fraction == 1, "85.7% beats the 80% target")
    }

    @Test func frequencyCountsEachCompletion() {
        let goal = GoalSnapshot(title: "Read 5 times a week", horizon: .shortTerm, measurement: .frequency, targetValue: 5, startDate: date(1))
        var task = readDaily
        task.goalID = goal.id
        // Week of Sun Dec 20: completions on the 20th only.
        #expect(progress(goal, GoalGraph(goals: [goal], tasks: [task])).current == 1)
    }

    @Test func taskBasedCountsRepeatsButMilestonesIgnoreThem() {
        let goal = GoalSnapshot(title: "Read 30 sessions", horizon: .longTerm, measurement: .taskBased, targetValue: 30, startDate: date(1))
        let milestone = MilestoneSnapshot(goalID: goal.id, title: "First week")
        var task = readDaily
        task.goalID = goal.id
        var onMilestone = readDaily
        onMilestone.id = UUID()
        onMilestone.milestoneID = milestone.id
        let graph = GoalGraph(goals: [goal], milestones: [milestone], tasks: [task, onMilestone])
        #expect(progress(goal, graph).current == 12)
        #expect(ProgressEngine.progress(of: milestone, in: graph, context: context).totalItems == 0)
    }
}
