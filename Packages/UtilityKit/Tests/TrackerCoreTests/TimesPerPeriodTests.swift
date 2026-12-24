import Foundation
import Testing
@testable import TrackerCore

private func calendar(firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    calendar.firstWeekday = firstWeekday
    return calendar
}

private let monday = calendar(firstWeekday: 2)
private let sunday = calendar(firstWeekday: 1)

private func nov(_ day: Int, _ hour: Int = 0, month: Int = 11) -> Date {
    monday.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}

/// The user's example (2026-12-24): gym 3 times a week, different days each week,
/// starting Monday Nov 2, 2026.
private let gymDays: [Date] = [
    nov(2, 18), nov(4, 18), nov(6, 18),        // week 1: Mon Wed Fri
    nov(13, 18), nov(14, 18), nov(15, 18),     // week 2: Fri Sat Sun
    nov(17, 18), nov(20, 18), nov(21, 18),     // week 3: Tue Fri Sat
    nov(23, 18), nov(27, 18), nov(28, 18),     // week 4: Mon Fri Sat
    nov(2, 18, month: 12), nov(3, 18, month: 12), nov(5, 18, month: 12), // week 5: Wed Thu Sat
]

private func gym(through end: Date) -> RecurrenceInfo {
    let rule = RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3)
    let done = gymDays.filter { $0 <= end }.map { CompletionSnapshot(occurrenceDate: $0, completedAt: $0) }
    return RecurrenceInfo(rule: rule, anchor: nov(2), completions: done)
}

@Suite struct TimesPerPeriodTests {
    @Test func fiveGoodWeeksEarnTheBadgeOnSaturdayOfWeekFive() {
        let friday = DateContext(calendar: monday, now: nov(4, 21, month: 12))
        let before = HabitEngine.status(gym(through: friday.now), hasDueTime: false, context: friday)!
        #expect(before.streak == 4 && !before.hasBadge, "week 5 has 2 of 3 on Friday")
        #expect(before.history.last?.outcome == .pending)

        let saturday = DateContext(calendar: monday, now: nov(5, 21, month: 12))
        let after = HabitEngine.status(gym(through: saturday.now), hasDueTime: false, context: saturday)!
        #expect(after.streak == 5 && after.hasBadge)
        #expect(after.missedCount == 0)
    }

    @Test func sundayStartWeeksSplitWeekTwo() {
        // With weeks starting Sunday, Sun Nov 15 belongs to week 3, so week 2
        // (Nov 8–14) has only 2 and is missed.
        let saturday = DateContext(calendar: sunday, now: nov(5, 21, month: 12))
        let status = HabitEngine.status(gym(through: saturday.now), hasDueTime: false, context: saturday)!
        #expect(status.missedCount >= 1)
        #expect(!status.hasBadge)
    }

    @Test func progressAndDueDateWithinTheWeek() {
        let wednesday = DateContext(calendar: monday, now: nov(18, 12))
        let info = gym(through: wednesday.now)
        let progress = RecurrenceEngine.periodProgress(info, context: wednesday)!
        #expect(progress.done == 1 && progress.target == 3 && !progress.isDone)
        // Due by Sunday of this week.
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: wednesday) == nov(22))

        // Saturday after the 3rd: done, so due by next Sunday.
        let saturday = DateContext(calendar: monday, now: nov(21, 20))
        #expect(RecurrenceEngine.currentOccurrence(gym(through: saturday.now), hasDueTime: false, context: saturday) == nov(29))
    }

    @Test func shortWeekIsAMissAndExtrasDontCarryOver() {
        let rule = RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3)
        // Week 1: four visits. Week 2: two. Now: Wednesday of week 3.
        let visits = [nov(2), nov(3), nov(4), nov(5), nov(10), nov(12)].map { CompletionSnapshot(occurrenceDate: $0, completedAt: $0) }
        let info = RecurrenceInfo(rule: rule, anchor: nov(2), completions: visits)
        let status = HabitEngine.status(info, hasDueTime: false, context: DateContext(calendar: monday, now: nov(18, 12)))!
        #expect(status.history.map(\.outcome) == [.done, .missed, .pending])
        #expect(status.streak == 0)
    }

    @Test func pausedWeekIsFrozen() {
        let rule = RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3)
        let visits = [nov(2), nov(3), nov(4), nov(9)].map { CompletionSnapshot(occurrenceDate: $0, completedAt: $0) }
        let info = RecurrenceInfo(rule: rule, anchor: nov(2), completions: visits,
                                  pauses: [PauseSnapshot(start: nov(11), end: nov(16))])
        let status = HabitEngine.status(info, hasDueTime: false, context: DateContext(calendar: monday, now: nov(18, 12)))!
        #expect(status.history.map(\.outcome) == [.done, .paused, .pending])
        #expect(status.streak == 1 && status.missedCount == 0)
    }

    @Test func monthlyQuotaAndSummary() {
        let rule = RecurrenceRule(frequency: .monthly, mode: .timesPerPeriod, timesPerPeriod: 4)
        #expect(rule.summary(calendar: monday) == "4 times a month")
        #expect(RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3).summary(calendar: monday) == "3 times a week")
        #expect(RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 2).summary(calendar: monday) == "Twice a week")
        #expect(rule.isHabitEligible)
        let periods = rule.periods(anchor: nov(15), through: nov(5, month: 12), calendar: monday)
        #expect(periods.count == 2)
    }
}
