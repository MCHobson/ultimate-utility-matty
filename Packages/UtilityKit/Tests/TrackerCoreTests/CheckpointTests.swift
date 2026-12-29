import Foundation
import Testing
@testable import TrackerCore

private typealias Checkpoint = ProgressEngine.Checkpoint

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

private func day(_ n: Int) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: n, hour: 8))!
}

/// The user's example (2026-12-25): lose 30 lbs, 215 → 185, with a milestone
/// every 5 lbs that completes itself when a weigh-in reaches it.
@Suite struct CheckpointTests {
    let goal = GoalSnapshot(title: "Lose 30 lbs", horizon: .longTerm, measurement: .targetValue,
                            targetValue: 185, startValue: 215, startDate: day(1))
    var milestones: [MilestoneSnapshot] {
        [210, 205, 200, 195, 190, 185].enumerated().map { index, value in
            MilestoneSnapshot(goalID: goal.id, title: "Reach \(value) lbs", order: index, checkpointValue: Double(value))
        }
    }
    let context = DateContext(calendar: calendar, now: day(28))

    func weighIns(_ values: [(Int, Double)]) -> [ProgressEntrySnapshot] {
        values.map { ProgressEntrySnapshot(goalID: goal.id, date: day($0.0), value: $0.1) }
    }

    @Test func milestonesAreLive() {
        // Down to 204, then back up to 206: without grace 205 un-checks.
        let entries = weighIns([(3, 212), (10, 209), (17, 204), (24, 206)])
        let graph = GoalGraph(goals: [goal], milestones: milestones, entries: entries)
        let done = milestones.map { ProgressEngine.progress(of: $0, in: graph, context: context).isComplete }
        #expect(done == [true, false, false, false, false, false])
        let m205 = ProgressEngine.checkpoint(of: milestones[1], goal: goal, entries: entries)
        #expect(m205?.isReached == false)
        #expect(m205?.reachedAt == day(17))
        #expect(m205?.over == 1)
        #expect(ProgressEngine.nextCheckpoint(of: goal.id, in: graph, context: context)?.checkpointValue == 205)
    }

    /// The user's rule: 3 lbs of grace for daily weigh-ins.
    @Test func graceKeepsAMilestoneCheckedUntilPassed() {
        var graceful = goal
        graceful.milestoneGrace = 3
        func status(_ values: [(Int, Double)]) -> Checkpoint? {
            ProgressEngine.checkpoint(of: milestones[1], goal: graceful, entries: weighIns(values))
        }
        // 204 → 207: within 3 of 205, still checked, 2 over.
        let within = status([(3, 210), (10, 204), (11, 207)])
        #expect(within?.isReached == true)
        #expect(within?.over == 2)
        #expect(within?.fraction == 1)
        // 204 → 208.5: past the grace, un-checked.
        let past = status([(3, 210), (10, 204), (11, 208.5)])
        #expect(past?.isReached == false)
        #expect(past?.over == 3.5)
        // Back to 205 checks it again, from that day.
        let again = status([(3, 210), (10, 204), (11, 208.5), (12, 205)])
        #expect(again?.isReached == true)
        #expect(again?.reachedAt == day(12))
        #expect(again?.over == 0)
        // Never reached: no "over".
        #expect(status([(3, 207)])?.over == 0)
    }

    @Test func savingsWithdrawalUnchecks() {
        let save = GoalSnapshot(title: "Save $100", horizon: .longTerm, measurement: .numeric,
                                targetValue: 100, startDate: day(1))
        let m75 = MilestoneSnapshot(goalID: save.id, title: "$75", checkpointValue: 75)
        let entries = [(2, 90.0), (9, -45.59)].map { ProgressEntrySnapshot(goalID: save.id, date: day($0.0), value: $0.1) }
        let status = ProgressEngine.checkpoint(of: m75, goal: save, entries: entries)
        #expect(status?.isReached == false)
        #expect(status?.reachedAt == day(2))
        #expect(abs((status?.over ?? 0) - 30.59) < 0.0001)
        #expect(status?.goingDown == false)
    }

    @Test func weighInsCompleteMilestones() {
        let entries = weighIns([(3, 212), (10, 209), (17, 204), (24, 204.5)])
        var graceful = goal
        graceful.milestoneGrace = 3
        let graph = GoalGraph(goals: [graceful], milestones: milestones, entries: entries)
        let done = milestones.map { ProgressEngine.progress(of: $0, in: graph, context: context).isComplete }
        #expect(done == [true, true, false, false, false, false])
        let m205 = ProgressEngine.checkpoint(of: milestones[1], goal: graceful, entries: entries)
        #expect(m205?.reachedAt == day(17))
        let m200 = ProgressEngine.checkpoint(of: milestones[2], goal: goal, entries: entries)
        #expect(m200?.reachedAt == nil)
        #expect(m200?.remaining == 4.5)
        #expect(m200?.fraction == 10.5 / 15.0)

        #expect(ProgressEngine.nextCheckpoint(of: goal.id, in: graph, context: context)?.checkpointValue == 200)
        // The goal itself still follows the latest weigh-in.
        #expect(ProgressEngine.progress(of: goal.id, in: graph, context: context).current == 204.5)
    }

    @Test func gainingGoalsCountUpward() {
        let gain = GoalSnapshot(title: "Squat 100 kg", horizon: .longTerm, measurement: .targetValue,
                                targetValue: 100, startValue: 60, startDate: day(1))
        let milestone = MilestoneSnapshot(goalID: gain.id, title: "80 kg", checkpointValue: 80)
        let entries = [ProgressEntrySnapshot(goalID: gain.id, date: day(5), value: 82)]
        #expect(ProgressEngine.checkpoint(of: milestone, goal: gain, entries: entries)?.reachedAt == day(5))
    }

    @Test func numericGoalsUseTheRunningTotal() {
        let save = GoalSnapshot(title: "Save $2,000", horizon: .longTerm, measurement: .numeric,
                                targetValue: 2_000, startDate: day(1))
        let milestone = MilestoneSnapshot(goalID: save.id, title: "$500", checkpointValue: 500)
        let entries = [(2, 200.0), (9, 200.0), (16, 150.0)].map {
            ProgressEntrySnapshot(goalID: save.id, date: day($0.0), value: $0.1)
        }
        let status = ProgressEngine.checkpoint(of: milestone, goal: save, entries: entries)
        #expect(status?.reachedAt == day(16))
        #expect(status?.remaining == 0)
    }

    @Test func otherGoalsAndPlainMilestonesAreUnchanged() {
        let tasks = GoalSnapshot(title: "Finish course", horizon: .longTerm, measurement: .taskBased, startDate: day(1))
        let withValue = MilestoneSnapshot(goalID: tasks.id, title: "Half", checkpointValue: 5)
        #expect(ProgressEngine.checkpoint(of: withValue, goal: tasks, entries: []) == nil)
        let plain = MilestoneSnapshot(goalID: goal.id, title: "See a nutritionist")
        #expect(ProgressEngine.checkpoint(of: plain, goal: goal, entries: []) == nil)
    }

    @Test func markedByHandStillCounts() {
        var milestone = milestones[5]
        milestone.completedAt = day(20)
        let graph = GoalGraph(goals: [goal], milestones: [milestone], entries: weighIns([(3, 212)]))
        #expect(ProgressEngine.progress(of: milestone, in: graph, context: context).isComplete)
    }
}

@Suite struct GoalLogRulesTests {
    @Test func sameDaySameValueIsADuplicate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let goal = UUID()
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 7))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 20))!
        let tomorrow = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 7))!
        let existing = [ProgressEntrySnapshot(goalID: goal, date: morning, value: 203.4)]
        #expect(GoalLogRules.isDuplicate(value: 203.4, at: evening, existing: existing, calendar: calendar))
        #expect(!GoalLogRules.isDuplicate(value: 202.8, at: evening, existing: existing, calendar: calendar))
        #expect(!GoalLogRules.isDuplicate(value: 203.4, at: tomorrow, existing: existing, calendar: calendar))
        #expect(GoalLogRules.acceptsValues(.targetValue) && !GoalLogRules.acceptsValues(.taskBased))
    }
}
