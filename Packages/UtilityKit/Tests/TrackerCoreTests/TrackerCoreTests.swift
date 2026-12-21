import Foundation
import Testing
@testable import TrackerCore

@Suite struct DomainTests {
    @Test func prioritiesSortLowToHigh() {
        #expect([Priority.high, .none, .medium, .low].sorted() == [.none, .low, .medium, .high])
    }

    @Test func allSevenGoalMeasurementTypesExist() {
        #expect(GoalMeasurement.allCases.count == 7)
    }

    @Test func habitThresholdDefaultsMatchPlan() {
        let thresholds = HabitThresholds.default
        #expect(thresholds.badgeStreak == 5)
        #expect(thresholds.gracePassInterval == 8)
        #expect(thresholds.maxGracePasses == 1)
    }

    @Test func habitThresholdsClampNonsense() {
        let thresholds = HabitThresholds(badgeStreak: 0, gracePassInterval: -3, maxGracePasses: -1)
        #expect(thresholds == HabitThresholds(badgeStreak: 1, gracePassInterval: 1, maxGracePasses: 0))
    }

    @Test func trackerModuleIDIsStable() {
        #expect(TrackerModule.descriptor.id == "tracker")
    }
}

@Suite struct DateContextTests {
    @Test func todayFollowsTheInjectedTimeZone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        // 2026-12-21 03:30 UTC is still Dec 20 in New York.
        let now = Date(timeIntervalSince1970: 1_797_823_800)
        let context = DateContext(calendar: calendar, now: now)

        #expect(calendar.component(.day, from: context.startOfToday) == 20)
        #expect(context.isToday(now))
        #expect(!context.isToday(now.addingTimeInterval(24 * 3600)))
    }
}
