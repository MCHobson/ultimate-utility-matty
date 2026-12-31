import Foundation
import Testing
@testable import TrackerCore

@Suite struct HealthDataTests {
    let zone = TimeZone(identifier: "America/New_York")!
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// The shape Shortcuts sends: all values, then all dates (made-up numbers).
    @Test func valuesThenDates() throws {
        let text = "8000\n11500\n6200\n13400\n9100\n4700\n10800\n7500\n12/21/26\n12/22/26\n12/23/26\n12/24/26\n12/25/26\n12/26/26\n12/27/26\n12/28/26"
        let points = try HealthDataParser.parse(text, timeZone: zone)
        #expect(points.count == 8)
        #expect(points.first == HealthPoint(date: day(2026, 12, 21), value: 8000))
        #expect(points.last == HealthPoint(date: day(2026, 12, 28), value: 7500))
    }

    @Test func longDecimalsAndPercentages() throws {
        let points = try HealthDataParser.parse("50.29999999999999\n7.100000000000001\n6/21/26\n6/22/26", timeZone: zone)
        let days = HealthSeries.byDay(points, metric: .protein, calendar: calendar)
        #expect(days.map(\.value) == [50.3, 7.1])
        #expect(HealthMetric.bodyFat.clean(0.25) == 25)
        #expect(HealthMetric.bloodOxygen.clean(97.45454545454544) == 97.5)
        #expect(HealthMetric.activeEnergy.clean(1200.6000000000001) == 1201)
        #expect(HealthMetric.weight.clean(180.0999945120053) == 180.1)
    }

    @Test func mismatchedCountsAreRejected() {
        #expect(throws: HealthDataError.countMismatch(values: 3, dates: 2)) {
            try HealthDataParser.parse("1\n2\n3\n12/21/26\n12/22/26", timeZone: zone)
        }
        #expect(throws: HealthDataError.empty) { try HealthDataParser.parse(" \n", timeZone: zone) }
        #expect(throws: HealthDataError.unreadable("hello")) { try HealthDataParser.parse("hello", timeZone: zone) }
    }

    @Test func otherShapes() throws {
        // Dates first, with times and the narrow space iOS puts before AM/PM.
        let timed = try HealthDataParser.parse("Dec 27, 2026 at 7:05\u{202F}AM\n180.5", timeZone: zone)
        #expect(timed.first?.value == 180.5)
        #expect(calendar.component(.hour, from: timed.first!.date) == 7)
        // Pairs on one line.
        let pairs = try HealthDataParser.parse("180, 5/24/25\n12/27/26: 6,500 steps", timeZone: zone)
        #expect(pairs == [HealthPoint(date: day(2025, 5, 24), value: 180), HealthPoint(date: day(2026, 12, 27), value: 6500)])
        let iso = try HealthDataParser.parse("2026-12-27\n180.4 lb", timeZone: zone)
        #expect(iso == [HealthPoint(date: day(2026, 12, 27), value: 180.4)])
    }

    @Test func oneValuePerDay() {
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 7))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 21))!
        let weights = HealthSeries.byDay([HealthPoint(date: evening, value: 205), HealthPoint(date: morning, value: 204)],
                                         metric: .weight, calendar: calendar)
        #expect(weights.map(\.value) == [205])
        let steps = HealthSeries.byDay([HealthPoint(date: day(2026, 12, 27), value: 5000),
                                        HealthPoint(date: day(2026, 12, 27), value: 8000)], metric: .steps, calendar: calendar)
        #expect(steps.map(\.value) == [8000])
    }

    /// "value - date" pairs that Shortcuts joined onto one line (made-up values).
    @Test func pairsOnOneLine() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let text = "12000 - Dec 20, 2026 at 12:10 AM 4100 - Dec 21, 2026 at 12:05 AM 9876 - Dec 22, 2026 at 7:41 AM 1,250 - Dec 23, 2026 at 1:09 AM"
        let points = try HealthDataParser.parse(text, timeZone: zone)
        #expect(points.map(\.value) == [12000, 4100, 9876, 1250])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(points[2].date == calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 7, minute: 41)))
        #expect(HealthSeries.byDay(points, metric: .steps, calendar: calendar).count == 4)
    }

    /// The same with short dates and no times (made-up values).
    @Test func pairsOnOneLineShortDates() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let text = "12000 - 12/20/26 4100 - 12/21/26 9876 - 12/22/26 10250 - 12/23/26"
        let points = try HealthDataParser.parse(text, timeZone: zone)
        #expect(points.map(\.value) == [12000, 4100, 9876, 10250])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(points[3].date == calendar.date(from: DateComponents(year: 2026, month: 12, day: 23)))
    }

    /// Other separators between value and date (made-up values).
    @Test func pairsWithOtherSeparators() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        for separator in [":", "|", "="] {
            let text = "12000 \(separator) 12/20/26 4100 \(separator) 12/21/26 9876 \(separator) Dec 22, 2026 at 7:41 AM"
            let points = try HealthDataParser.parse(text, timeZone: zone)
            #expect(points.map(\.value) == [12000, 4100, 9876], "separator \(separator)")
        }
        let iso = try HealthDataParser.parse("12000 : 2026-12-20 4100 : 2026-12-21 9876 - 2026-12-22", timeZone: zone)
        #expect(iso.map(\.value) == [12000, 4100, 9876])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(iso[1].date == calendar.date(from: DateComponents(year: 2026, month: 12, day: 21)))
        let lines = try HealthDataParser.parse("12000 : 12/20/26\n4100 : 12/21/26", timeZone: zone)
        #expect(lines.map(\.value) == [12000, 4100])
    }

    /// Email-style dates with weekday, seconds and offset (made-up values).
    @Test func pairsWithEmailStyleDates() throws {
        let zone = TimeZone(identifier: "America/Los_Angeles")!  // the text's own offset wins
        let text = "12000 : Sun, 20 Dec 2026 00:11:00 -0500 4100 : Mon, 21 Dec 2026 07:41:07 -0500 9876 : Tue, 22 Dec 2026 23:04:21 -0500"
        let points = try HealthDataParser.parse(text, timeZone: zone)
        #expect(points.map(\.value) == [12000, 4100, 9876])
        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!
        #expect(points[1].date == eastern.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 7, minute: 41, second: 7)))
        #expect(HealthSeries.byDay(points, metric: .steps, calendar: eastern).count == 3)
    }

    /// A name before each pair is skipped (made-up values).
    @Test func labelsBeforePairs() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let text = "Steps - 12000 : Sun, 20 Dec 2026 00:11:00 -0500 Steps - 4100 : Mon, 21 Dec 2026 07:41:07 -0500 Steps - 9876 : Tue, 22 Dec 2026 00:04:21 -0500"
        #expect(try HealthDataParser.parse(text, timeZone: zone).map(\.value) == [12000, 4100, 9876])
        let lines = "Active Energy: 520 - 12/20/26\nActive Energy: 430 - 12/21/26"
        #expect(try HealthDataParser.parse(lines, timeZone: zone).map(\.value) == [520, 430])
        // Formats without names are unchanged.
        let plain = "12000 - Dec 20, 2026 at 12:10 AM 4100 - Dec 21, 2026 at 12:05 AM"
        #expect(try HealthDataParser.parse(plain, timeZone: zone).map(\.value) == [12000, 4100])
    }
}
