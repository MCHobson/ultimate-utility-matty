import Foundation
import Testing
@testable import TrackerCore

private let context: DateContext = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    calendar.firstWeekday = 1 // Sunday
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
    return DateContext(calendar: calendar, now: now)
}()

@Suite struct TimeTrackingTests {
    let task = UUID(), other = UUID(), goal = UUID()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = day
        components.hour = hour; components.minute = minute
        return context.calendar.date(from: components)!
    }

    @Test func onlyOneTimerRuns() {
        let entries = [
            TimeEntrySnapshot(taskID: task, start: at(21, 8), end: at(21, 9)),
            TimeEntrySnapshot(taskID: other, start: at(21, 10), end: nil),
        ]
        #expect(TimerRules.running(in: entries)?.taskID == other)
        #expect(TimerRules.entriesToStop(beforeStarting: .task(task), in: entries) == [entries[1].id])
        #expect(TimerRules.isRunning(.task(other), in: entries))
        #expect(!TimerRules.isRunning(.task(task), in: entries))
    }

    @Test func newestRunningWinsWithBadData() {
        let older = TimeEntrySnapshot(taskID: task, start: at(21, 8), end: nil)
        let newer = TimeEntrySnapshot(goalID: goal, start: at(21, 9), end: nil)
        #expect(TimerRules.running(in: [older, newer])?.id == newer.id)
        #expect(Set(TimerRules.entriesToStop(beforeStarting: .task(other), in: [older, newer])) == [older.id, newer.id])
    }

    @Test func forgottenTimer() {
        let entry = TimeEntrySnapshot(taskID: task, start: at(21, 1), end: nil)
        #expect(!TimerRules.looksForgotten(entry, now: at(21, 3, 59)))
        #expect(TimerRules.looksForgotten(entry, now: at(21, 4)))
    }

    @Test func manualEntryChecks() {
        let now = at(21, 12)
        #expect(TimerRules.problem(start: at(21, 9), end: at(21, 10), now: now) == nil)
        #expect(TimerRules.problem(start: at(21, 10), end: at(21, 10), now: now) == .endsBeforeStart)
        #expect(TimerRules.problem(start: at(21, 11), end: at(21, 13), now: now) == .inFuture)
        #expect(TimerRules.problem(start: at(19, 9), end: at(21, 10), now: now) == .longerThanADay)
    }

    @Test func totalsPerTargetCountRunningTimer() {
        let entries = [
            TimeEntrySnapshot(taskID: task, start: at(21, 8), end: at(21, 9)),
            TimeEntrySnapshot(taskID: task, start: at(21, 11), end: nil),
            TimeEntrySnapshot(goalID: goal, start: at(21, 9), end: at(21, 9, 30)),
        ]
        let now = at(21, 11, 15)
        #expect(TimeTotals.total(for: .task(task), in: entries, now: now) == 75 * 60)
        #expect(TimeTotals.total(for: .goal(goal), in: entries, now: now) == 30 * 60)
    }

    @Test func todayClipsEntriesCrossingMidnight() {
        // context.now is Dec 21, 12:00 in New York.
        let entries = [
            TimeEntrySnapshot(taskID: task, start: at(20, 23), end: at(21, 1)),   // 1h today
            TimeEntrySnapshot(taskID: task, start: at(20, 9), end: at(20, 10)),   // yesterday
            TimeEntrySnapshot(taskID: task, start: at(21, 9), end: at(21, 9, 45)), // 45m today
        ]
        #expect(TimeTotals.today(entries, context: context) == 105 * 60)
    }

    @Test func thisWeek() {
        // Dec 21 2026 is a Monday; US weeks start Sunday Dec 20.
        let entries = [
            TimeEntrySnapshot(taskID: task, start: at(19, 9), end: at(19, 10)),  // Saturday: last week
            TimeEntrySnapshot(taskID: task, start: at(20, 9), end: at(20, 10)),  // Sunday
            TimeEntrySnapshot(taskID: task, start: at(21, 9), end: at(21, 10)),  // Monday
        ]
        #expect(TimeTotals.thisWeek(entries, context: context) == 2 * 3600)
    }

    @Test func durationText() {
        #expect(DurationText.short(0) == "0m")
        #expect(DurationText.short(30) == "<1m")
        #expect(DurationText.short(45 * 60) == "45m")
        #expect(DurationText.short(2 * 3600) == "2h")
        #expect(DurationText.short(80 * 60 + 59) == "1h 20m")
        #expect(DurationText.clock(245) == "4:05")
        #expect(DurationText.clock(3723) == "1:02:03")
    }
}
