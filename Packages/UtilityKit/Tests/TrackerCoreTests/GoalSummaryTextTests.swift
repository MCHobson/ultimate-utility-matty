import Testing
@testable import TrackerCore

@Suite struct GoalSummaryTextTests {
    private func text(_ m: GoalMeasurement, _ current: Double, _ target: Double, unit: String = "", period: FrequencyPeriod = .week) -> String {
        GoalSummaryText.summary(measurement: m, progress: GoalProgress(fraction: 0, current: current, target: target, isComplete: false),
                                unit: unit, frequencyPeriod: period)
    }

    @Test func eachTypeReadsNaturally() {
        #expect(text(.taskBased, 4, 20) == "4 of 20 tasks")
        #expect(text(.numeric, 70, 100, unit: "$") == "$70 of $100")
        #expect(text(.numeric, 7_500, 10_000, unit: "$") == "$7,500 of $10,000")
        #expect(text(.numeric, 120, 300, unit: "pages") == "120 of 300 pages")
        #expect(text(.targetValue, 191, 185, unit: "lbs") == "Now 191 lbs · target 185 lbs")
        #expect(text(.frequency, 2, 3) == "2 of 3 times this week")
        #expect(text(.frequency, 0, 1, period: .month) == "0 of 1 time this month")
        #expect(text(.duration, 6.5, 100) == "6.5 of 100 hours")
        #expect(text(.milestoneBased, 1, 3) == "1 of 3 milestones")
        #expect(text(.habitBased, 75, 80) == "75% on time · target 80%")
    }

    @Test func percentRoundsDown() {
        #expect(GoalSummaryText.percent(GoalProgress(fraction: 0.999, current: 0, target: 0, isComplete: false)) == "99%")
        #expect(GoalSummaryText.percent(GoalProgress(fraction: 1, current: 0, target: 0, isComplete: true)) == "100%")
    }
}
