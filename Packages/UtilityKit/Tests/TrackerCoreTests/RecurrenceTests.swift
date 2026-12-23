import Foundation
import Testing
@testable import TrackerCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    calendar.firstWeekday = 1 // Sunday
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func at(_ now: Date) -> DateContext { DateContext(calendar: calendar, now: now) }

@Suite struct RecurrenceRuleTests {
    @Test func dailyEveryTwoDaysKeepsTime() {
        let rule = RecurrenceRule(frequency: .daily, interval: 2)
        let dates = rule.occurrences(anchor: date(2026, 12, 1, 9, 30), through: date(2026, 12, 7, 23), calendar: calendar)
        #expect(dates == [date(2026, 12, 1, 9, 30), date(2026, 12, 3, 9, 30), date(2026, 12, 5, 9, 30), date(2026, 12, 7, 9, 30)])
    }

    @Test func weeklyOnSeveralDaysStartsAtAnchor() {
        // Anchor Wednesday Dec 2; Mon/Wed/Fri. Monday Nov 30 is before the anchor, so skipped.
        let rule = RecurrenceRule(frequency: .weekly, weekdays: [2, 4, 6])
        let dates = rule.occurrences(anchor: date(2026, 12, 2), through: date(2026, 12, 9), calendar: calendar)
        #expect(dates == [date(2026, 12, 2), date(2026, 12, 4), date(2026, 12, 7), date(2026, 12, 9)])
    }

    @Test func everyOtherWeekUsesAnchorWeekday() {
        let rule = RecurrenceRule(frequency: .weekly, interval: 2)
        let dates = rule.occurrences(anchor: date(2026, 1, 2), through: date(2026, 2, 13), calendar: calendar)
        #expect(dates == [date(2026, 1, 2), date(2026, 1, 16), date(2026, 1, 30), date(2026, 2, 13)])
    }

    @Test func monthlyClampsToShortMonths() {
        let rule = RecurrenceRule(frequency: .monthly, dayOfMonth: 31)
        let dates = rule.occurrences(anchor: date(2027, 1, 31), through: date(2027, 4, 30), calendar: calendar)
        #expect(dates == [date(2027, 1, 31), date(2027, 2, 28), date(2027, 3, 31), date(2027, 4, 30)])
    }

    @Test func endDateStopsTheRule() {
        let rule = RecurrenceRule(frequency: .daily, endDate: date(2026, 12, 3))
        #expect(rule.occurrences(anchor: date(2026, 12, 1), through: date(2027, 1, 1), calendar: calendar).count == 3)
        #expect(rule.nextOccurrence(after: date(2026, 12, 3), anchor: date(2026, 12, 1), calendar: calendar) == nil)
    }

    @Test func afterCompletionCountsFromTheDayDone() {
        let rule = RecurrenceRule(frequency: .daily, interval: 3, mode: .afterCompletion)
        let next = rule.dueAfterCompletion(at: date(2026, 12, 10, 21), anchor: date(2026, 12, 1, 8), calendar: calendar)
        #expect(next == date(2026, 12, 13, 8))
        #expect(!rule.isHabitEligible)
    }

    @Test func summaries() {
        #expect(RecurrenceRule(frequency: .daily).summary(calendar: calendar) == "Every day")
        #expect(RecurrenceRule(frequency: .weekly, interval: 2, weekdays: [6, 2]).summary(calendar: calendar) == "Every 2 weeks on Mon, Fri")
        #expect(RecurrenceRule(frequency: .monthly).summary(calendar: calendar, anchor: date(2026, 12, 15)) == "Every month on day 15")
        #expect(RecurrenceRule(frequency: .daily, interval: 3, mode: .afterCompletion).summary(calendar: calendar) == "3 days after done")
    }
}

@Suite struct CurrentOccurrenceTests {
    let rule = RecurrenceRule(frequency: .daily)
    let anchor = date(2026, 12, 1)

    @Test func futureAnchorIsTheFirstOccurrence() {
        let info = RecurrenceInfo(rule: rule, anchor: date(2026, 12, 25))
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: at(date(2026, 12, 21, 12))) == date(2026, 12, 25))
    }

    @Test func todayUntilDoneThenTomorrow() {
        var info = RecurrenceInfo(rule: rule, anchor: anchor)
        let now = at(date(2026, 12, 21, 12))
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: now) == date(2026, 12, 21))
        info.completions = [CompletionSnapshot(occurrenceDate: date(2026, 12, 21), completedAt: date(2026, 12, 21, 10))]
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: now) == date(2026, 12, 22))
    }

    @Test func missedOccurrenceIsSkippedOnceTheNextComesDue() {
        let weekly = RecurrenceRule(frequency: .weekly)
        let info = RecurrenceInfo(rule: weekly, anchor: date(2026, 12, 7))
        // Dec 14 not done: overdue on the 15th, then replaced by the 21st.
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: at(date(2026, 12, 15, 9))) == date(2026, 12, 14))
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: at(date(2026, 12, 21, 9))) == date(2026, 12, 21))
    }

    @Test func timedOccurrenceComesDueAtItsTime() {
        let info = RecurrenceInfo(rule: rule, anchor: date(2026, 12, 1, 18))
        // At 9am on the 21st, the 6pm occurrence of the 20th is still the open one.
        #expect(RecurrenceEngine.currentOccurrence(info, hasDueTime: true, context: at(date(2026, 12, 21, 9))) == date(2026, 12, 20, 18))
    }
}

@Suite struct HabitEngineTests {
    /// PLAN.md §3.1 worked example: "Set aside $10 every 2 weeks".
    /// Paychecks 1–8 done, 9 missed, 10 done, 11 missed.
    let rule = RecurrenceRule(frequency: .weekly, interval: 2)
    let anchor = date(2026, 1, 2) // a Friday

    private func paycheck(_ n: Int) -> Date {
        calendar.date(byAdding: .weekOfYear, value: (n - 1) * 2, to: anchor)!
    }

    private func info(done: [Int]) -> RecurrenceInfo {
        RecurrenceInfo(rule: rule, anchor: anchor, completions: done.map {
            CompletionSnapshot(occurrenceDate: paycheck($0), completedAt: paycheck($0).addingTimeInterval(9 * 3600))
        })
    }

    /// Status in the evening of paycheck `n`'s day.
    private func status(done: [Int], evening n: Int) -> HabitStatus {
        HabitEngine.status(info(done: done), hasDueTime: false, context: at(paycheck(n).addingTimeInterval(20 * 3600)))!
    }

    @Test func workedExample() {
        let s4 = status(done: [1, 2, 3, 4], evening: 4)
        #expect(s4.streak == 4 && !s4.hasBadge && s4.towardBadge == 4)

        let s5 = status(done: [1, 2, 3, 4, 5], evening: 5)
        #expect(s5.streak == 5 && s5.hasBadge && !s5.hasGracePass)

        let s8 = status(done: Array(1...8), evening: 8)
        #expect(s8.streak == 8 && s8.hasBadge && s8.hasGracePass && s8.towardPass == 0)

        // Evening of paycheck 10, before doing it: 9 was missed and forgiven.
        let s9 = status(done: Array(1...8), evening: 10)
        #expect(s9.streak == 8 && s9.hasBadge && !s9.hasGracePass)
        #expect(s9.history[8].outcome == .missed && s9.history[8].forgiven)
        #expect(s9.history[9].outcome == .pending)

        let s10 = status(done: Array(1...8) + [10], evening: 10)
        #expect(s10.streak == 9 && s10.hasBadge && s10.towardPass == 1)

        // Paycheck 11 missed with no pass: badge removed, streak reset, best kept.
        let s11 = status(done: Array(1...8) + [10], evening: 12)
        #expect(s11.streak == 0 && !s11.hasBadge && !s11.hasGracePass)
        #expect(s11.bestStreak == 9)
        #expect(s11.doneCount == 9 && s11.missedCount == 2)
    }

    @Test func lateButBeforeTheNextCountsAsDone() {
        var late = info(done: [])
        late.completions = [CompletionSnapshot(occurrenceDate: paycheck(1), completedAt: paycheck(2).addingTimeInterval(-60))]
        let status = HabitEngine.status(late, hasDueTime: false, context: at(paycheck(2).addingTimeInterval(3600)))!
        #expect(status.history[0].outcome == .done)
        #expect(status.streak == 1)
    }

    @Test func passesDoNotStack() {
        let s = status(done: Array(1...17), evening: 17)
        #expect(s.hasGracePass)
        #expect(s.towardPass == 0, "no progress toward a second pass while one is held")
    }

    @Test func reEarningNeedsFiveFromZero() {
        // 1–3 done, 4 missed (no pass yet), then 5–8 done: 4 in a row, no badge.
        let s = status(done: [1, 2, 3, 5, 6, 7, 8], evening: 8)
        #expect(s.streak == 4 && !s.hasBadge)
        let s2 = status(done: [1, 2, 3, 5, 6, 7, 8, 9], evening: 9)
        #expect(s2.streak == 5 && s2.hasBadge)
    }

    @Test func pauseFreezesEverything() {
        var paused = info(done: [1, 2, 3, 4, 5])
        // Paused the morning after paycheck 5 until just after paycheck 8.
        paused.pauses = [PauseSnapshot(start: paycheck(5).addingTimeInterval(86_400), end: paycheck(8).addingTimeInterval(86_400))]
        let s = HabitEngine.status(paused, hasDueTime: false, context: at(paycheck(9).addingTimeInterval(20 * 3600)))!
        #expect(s.history[5].outcome == .paused && s.history[6].outcome == .paused && s.history[7].outcome == .paused)
        #expect(s.streak == 5 && s.hasBadge, "paused occurrences are neither misses nor completions")
        #expect(s.missedCount == 0)
        #expect(!s.isPaused)
    }

    @Test func openOccurrenceWhenPauseStartsIsNotAMiss() {
        var paused = info(done: [1, 2])
        // Paycheck 3 still open when the pause starts the next day; pause still on.
        paused.pauses = [PauseSnapshot(start: paycheck(3).addingTimeInterval(86_400))]
        let s = HabitEngine.status(paused, hasDueTime: false, context: at(paycheck(5).addingTimeInterval(3600)))!
        #expect(s.history[2].outcome == .paused)
        #expect(s.streak == 2 && s.isPaused && s.missedCount == 0)
    }

    @Test func customThresholds() {
        let thresholds = HabitThresholds(badgeStreak: 3, gracePassInterval: 4, maxGracePasses: 1)
        let s = HabitEngine.status(info(done: [1, 2, 3, 4]), hasDueTime: false, thresholds: thresholds,
                                   context: at(paycheck(4).addingTimeInterval(20 * 3600)))!
        #expect(s.hasBadge && s.hasGracePass)
    }

    @Test func afterCompletionTasksAreNotEligible() {
        let rule = RecurrenceRule(frequency: .daily, interval: 3, mode: .afterCompletion)
        #expect(HabitEngine.status(RecurrenceInfo(rule: rule, anchor: anchor), hasDueTime: false, context: at(paycheck(3))) == nil)
    }

    @Test func dailyTaskBecomesAHabitOnDayFive() {
        let daily = RecurrenceRule(frequency: .daily)
        let start = date(2026, 12, 17)
        let completions = (0..<5).map { day -> CompletionSnapshot in
            let d = calendar.date(byAdding: .day, value: day, to: start)!
            return CompletionSnapshot(occurrenceDate: d, completedAt: d.addingTimeInterval(8 * 3600))
        }
        let s = HabitEngine.status(RecurrenceInfo(rule: daily, anchor: start, completions: completions), hasDueTime: false,
                                   context: at(date(2026, 12, 21, 20)))!
        #expect(s.hasBadge && s.streak == 5)
        #expect(s.keptRate == 1)
    }
}
