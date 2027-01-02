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

    /// Every metric, named the way Shortcuts names them, with units and the
    /// date styles Shortcuts can produce (made-up values).
    @Test func everyMetricNamed() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let samples: [(String, String, HealthMetric, Double)] = [
            ("Weight", "205.4 lb", .weight, 205.4),
            ("Body Fat Percentage", "0.182", .bodyFat, 18.2),
            ("Steps", "12,000", .steps, 12000),
            ("Active Energy", "520 kcal", .activeEnergy, 520),
            ("Resting Energy", "1,890.6", .restingEnergy, 1891),
            ("Dietary Energy", "2100 kcal", .dietaryEnergy, 2100),
            ("Protein", "95.5 g", .protein, 95.5),
            ("Carbohydrates", "180 g", .carbs, 180),
            ("Total Fat", "61.2", .fat, 61.2),
            ("Blood Oxygen", "97 %", .bloodOxygen, 97),
        ]
        let dates = ["Sun, 20 Dec 2026 00:11:00 -0500", "Mon, 21 Dec 2026 07:41:07 -0500"]
        let otherDates = ["2026-12-20", "Dec 21, 2026 at 7:41 AM"]
        for (name, value, metric, expected) in samples {
            #expect(HealthNames.metric(name) == metric, "name \(name)")
            for (separator, pair) in [(":", dates), ("-", otherDates)] {
                // One metric, named, all on one line — the shape Shortcuts gives.
                let text = pair.map { "\(name) - \(value) \(separator) \($0)" }.joined(separator: " ")
                let points = try HealthDataParser.parse(text, timeZone: zone)
                let days = HealthSeries.byDay(points, metric: metric, calendar: calendar)
                #expect(days.count == 2, "\(text)")
                #expect(days.last?.value == expected, "\(text) → \(days.map(\.value))")
                // Several metrics at once.
                let named = try HealthNames.parse(text, timeZone: zone)
                #expect(named.map(\.0) == [metric] && named.first?.1.count == 2, "\(text)")
            }
        }
        // All ten in one text, mixed date styles, each value saved to its metric.
        let all = samples.enumerated().map { index, sample in
            "\(sample.0) - \(sample.1) : \(index.isMultiple(of: 2) ? dates[0] : otherDates[1])"
        }.joined(separator: " ")
        let parsed = try HealthNames.parse(all, timeZone: zone)
        #expect(parsed.map(\.0) == samples.map(\.2))
        for ((metric, points), sample) in zip(parsed, samples) {
            #expect(HealthSeries.byDay(points, metric: metric, calendar: calendar).first?.value == sample.3, "\(metric)")
        }
        // Lines work too, and a time with AM/PM before a name isn't taken as part of it.
        let lines = "Steps - 8000 - Dec 20, 2026 at 12:11 AM Weight - 205.4 - Dec 20, 2026 at 7:30 AM\nProtein: 95 : 12/21/26"
        #expect(try HealthNames.parse(lines, timeZone: zone).map(\.0) == [.steps, .weight, .protein])
        #expect(HealthNames.names(in: lines) == ["Steps", "Weight", "Protein"])
    }

    @Test func nameErrors() {
        #expect(throws: HealthDataError.unknownName("Heart Rate")) {
            try HealthNames.parse("Heart Rate - 60 : 2026-12-20", timeZone: .current)
        }
        #expect(throws: HealthDataError.noNames) { try HealthNames.parse("8000 : 2026-12-20", timeZone: .current) }
        #expect(HealthNames.metric("Blood Oxygen Saturation") == .bloodOxygen)
        #expect(HealthNames.metric("Active Energy Burned") == .activeEnergy)
        #expect(HealthNames.metric("carbs") == .carbs)
    }

    /// "Name | value | date" rows run together (made-up values).
    @Test func pipeSeparatedNamedRows() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let text = "Steps | 12000 | 2026-12-20  Steps | 4100 | 2026-12-21  Steps | 9876 | 2027-01-01"
        #expect(try HealthDataParser.parse(text, timeZone: zone).map(\.value) == [12000, 4100, 9876])
        let named = try HealthNames.parse(text + "  Weight | 205.4 lb | 2027-01-01  Blood Oxygen | 97 % | 2027-01-01", timeZone: zone)
        #expect(named.map(\.0) == [.steps, .weight, .bloodOxygen])
        #expect(named.map { $0.1.count } == [3, 1, 1])
        let rows = try HealthNames.parse("Protein | 95.5 g | 12/20/26\nProtein | 80 g | 12/21/26", timeZone: zone)
        #expect(rows.first?.1.map(\.value) == [95.5, 80])
    }

    /// Full-precision values Shortcuts gives for weight, rows starting with a space (made-up values).
    @Test func longDecimalsOnIndentedRows() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let text = "Weight | 209.1234567890123 lb | 2026-06-01\n Weight | 201.98765432109 lb | 2026-09-15\n Weight | 206.44999999 lb | 2027-01-01"
        for points in [try HealthDataParser.parse(text, timeZone: zone), try HealthNames.parse(text, timeZone: zone).first?.1 ?? []] {
            let days = HealthSeries.byDay(points, metric: .weight, calendar: calendar)
            #expect(days.map(\.value) == [209.1, 202.0, 206.4])
        }
    }

    /// "Cal|" with no space before the bar; Apple's "Active Calories" name (made-up values).
    @Test func activeCaloriesRows() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let text = "Active Calories | 1234.567 Cal| 2026-12-20  Active Calories | 480.0380000000001 Cal| 2026-12-21  Active Calories | 1601.493999999999 Cal| 2027-01-01"
        let named = try HealthNames.parse(text, timeZone: zone)
        #expect(named.map(\.0) == [.activeEnergy])
        #expect(HealthSeries.byDay(named[0].1, metric: .activeEnergy, calendar: calendar).map(\.value) == [1235, 480, 1601])
        #expect(try HealthDataParser.parse(text, timeZone: zone).count == 3)
        #expect(try HealthDataParser.parse("8000 |2026-12-20\n9000|2026-12-21", timeZone: zone).map(\.value) == [8000, 9000])
    }

    /// Every metric as "Name | value unit| date" rows, with the names and
    /// units Shortcuts uses and full-precision values (made-up values).
    @Test func everyMetricAsBarRows() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let rows: [(String, String, HealthMetric, Double)] = [
            ("Weight", "205.4302433680707 lb", .weight, 205.4),
            ("Body Fat Percentage", "0.1823 %", .bodyFat, 18.2),
            ("Steps", "12000", .steps, 12000),
            ("Active Calories", "1418.489 Cal", .activeEnergy, 1418),
            ("Resting Calories", "2046.489000000001 Cal", .restingEnergy, 2046),
            ("Dietary Calories", "2100.5 Cal", .dietaryEnergy, 2101),
            ("Dietary Energy", "2100.5 kcal", .dietaryEnergy, 2101),
            ("Protein", "95.53333333 g", .protein, 95.5),
            ("Carbohydrates", "180.0000001 g", .carbs, 180),
            ("Total Fat", "61.24999 g", .fat, 61.2),
            ("Blood Oxygen", "0.97 %", .bloodOxygen, 97),
            ("Blood Oxygen Saturation", "97 %", .bloodOxygen, 97),
        ]
        for (name, value, metric, expected) in rows {
            let text = "\(name) | \(value)| 2026-12-20  \(name) | \(value)| 2026-12-21"
            let named = try HealthNames.parse(text, timeZone: zone)
            #expect(named.map(\.0) == [metric], "\(text)")
            let days = HealthSeries.byDay(named.first?.1 ?? [], metric: metric, calendar: calendar)
            #expect(days.map(\.value) == [expected, expected], "\(text) → \(days.map(\.value))")
            #expect(try HealthDataParser.parse(text, timeZone: zone).count == 2, "\(text)")
        }
        // All of them in one text.
        let all = rows.map { "\($0.0) | \($0.1)| 2027-01-01" }.joined(separator: "  ")
        #expect(try HealthNames.parse(all, timeZone: zone).map(\.0)
                == [.weight, .bodyFat, .steps, .activeEnergy, .restingEnergy, .dietaryEnergy, .protein, .carbs, .fat, .bloodOxygen])
    }
}
