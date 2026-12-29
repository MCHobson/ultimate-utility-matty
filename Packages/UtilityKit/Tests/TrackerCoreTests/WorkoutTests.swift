import Foundation
import Testing
@testable import TrackerCore

/// Made-up workouts in the shapes Shortcuts sends.
@Suite struct WorkoutTests {
    let zone = TimeZone(identifier: "America/New_York")!
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func table() throws {
        let text = """
        Activity | Start Time | Duration | Distance | Calories
        --- | --- | --- | --- | ---
        Running | Dec 20, 2026 at 7:15 AM | 45 | 6.2 km | 410 kcal
        Cycling | Dec 18, 2026 at 6:30 PM | 1:05:00 | 12 mi | 520 cal
        Walking | Dec 17, 2026 at 12:05 PM | 30 |  |
        """
        let workouts = try WorkoutParser.parse(text, timeZone: zone)
        #expect(workouts.count == 3)
        #expect(workouts[0] == WorkoutPoint(type: "Running", start: at(20, 7, 15), minutes: 45, distanceKm: 6.2, calories: 410))
        #expect(workouts[1].minutes == 65)
        #expect(abs((workouts[1].distanceKm ?? 0) - 19.312128) < 0.0001)
        #expect(workouts[2].distanceKm == nil && workouts[2].calories == nil)
        #expect(WorkoutSummary.text(workouts) == "3 workouts · 2 hr 20 min · 25.5 km")
    }

    @Test func columnsInAnyOrder() throws {
        let text = "| Calories | Distance | Start Date | Type |\n|---|---|---|---|\n| 300 | 5000 m | 2026-12-19 at 8:00 AM | Rowing |"
        let workouts = try WorkoutParser.parse(text, timeZone: zone)
        #expect(workouts == [WorkoutPoint(type: "Rowing", start: at(19, 8, 0), distanceKm: 5, calories: 300)])
    }

    @Test func plainListOnOneLine() throws {
        let text = "Running 2026-12-20 at 7:15 AM Running 2026-12-18 at 6:30 PM Other 2026-12-18 at 5:10 PM Yoga Dec 17, 2026 at 9:00 AM"
        let workouts = try WorkoutParser.parse(text, timeZone: zone)
        #expect(workouts.map(\.type) == ["Running", "Running", "Other", "Yoga"])
        #expect(workouts[1].start == at(18, 18, 30))
        #expect(workouts[3].start == at(17, 9, 0))
    }

    @Test func errorsAndFilters() {
        #expect(throws: WorkoutDataError.empty) { try WorkoutParser.parse("  ", timeZone: zone) }
        #expect(throws: WorkoutDataError.noDate("hello there")) { try WorkoutParser.parse("hello there", timeZone: zone) }
        #expect(WorkoutFilter.matches("Running", filter: nil))
        #expect(WorkoutFilter.matches("Running", filter: ""))
        #expect(WorkoutFilter.matches("running", filter: "Running"))
        #expect(!WorkoutFilter.matches("Other", filter: "Running"))
        #expect(WorkoutParser.minutes("1h 54m") == 114)
        #expect(WorkoutParser.minutes("54:30") == 54.5)
        #expect(WorkoutPoint(type: "Running", start: at(20, 7, 15)).key == WorkoutPoint(type: "running", start: at(20, 7, 15).addingTimeInterval(20)).key)
    }

    @Test func entriesCountForFrequencyAndDurationGoals() {
        let context = DateContext(calendar: calendar, now: at(23, 12, 0))
        let weekly = GoalSnapshot(title: "Exercise 3 times a week", horizon: .shortTerm, measurement: .frequency,
                                  targetValue: 3, startDate: at(1, 0, 0))
        let hours = GoalSnapshot(title: "Train 10 hours", horizon: .shortTerm, measurement: .duration,
                                 targetValue: 10, startDate: at(1, 0, 0))
        let entries = [at(21, 7, 0), at(22, 7, 0), at(14, 7, 0)].map {
            ProgressEntrySnapshot(goalID: weekly.id, date: $0, value: 1)
        } + [ProgressEntrySnapshot(goalID: hours.id, date: at(21, 7, 0), value: 2.5)]
        let graph = GoalGraph(goals: [weekly, hours], entries: entries)
        // Only this week's two count (the week of Dec 20).
        #expect(ProgressEngine.progress(of: weekly.id, in: graph, context: context).current == 2)
        #expect(ProgressEngine.progress(of: hours.id, in: graph, context: context).fraction == 0.25)
    }
}
