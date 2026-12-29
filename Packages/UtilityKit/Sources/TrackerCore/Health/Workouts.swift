import Foundation

/// One workout from Apple Health, as Shortcuts sends it.
public struct WorkoutPoint: Equatable, Sendable {
    public var type: String
    public var start: Date
    public var minutes: Double?
    public var distanceKm: Double?
    public var calories: Double?

    public init(type: String, start: Date, minutes: Double? = nil, distanceKm: Double? = nil, calories: Double? = nil) {
        self.type = type
        self.start = start
        self.minutes = minutes
        self.distanceKm = distanceKm
        self.calories = calories
    }

    /// Workouts are matched by type and start minute.
    public var key: String { WorkoutPoint.key(type: type, start: start) }

    public static func key(type: String, start: Date) -> String {
        "\(type.lowercased())|\(Int((start.timeIntervalSince1970 / 60).rounded(.down)))"
    }
}

public enum WorkoutDataError: Error, Equatable, Sendable {
    case empty
    case noDate(String)

    public var message: String {
        switch self {
        case .empty:
            "No workouts were sent. Check that the action's Data is set to your workouts."
        case .noDate(let row):
            "Couldn't find a start date and time in “\(row)”."
        }
    }
}

/// Reads workouts Shortcuts sends:
/// - a table with a header row ("Activity | Start Time | Duration | Distance |
///   Calories"), columns matched by name, in any order;
/// - or a plain list "Running 2026-12-28 at 10:58 AM Running …", even on one line.
/// Duration is in minutes ("114", "114 min", "1:54:00", "1h 54m"); distance in
/// km, mi or m; calories in kcal or cal.
public enum WorkoutParser {
    public static func parse(_ text: String, timeZone: TimeZone = .current) throws -> [WorkoutPoint] {
        let cleaned = text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
        let lines = cleaned.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { throw WorkoutDataError.empty }
        if lines.contains(where: { $0.contains("|") }) {
            return try table(lines, timeZone: timeZone)
        }
        let list = plainList(lines.joined(separator: " "), timeZone: timeZone)
        guard !list.isEmpty else { throw WorkoutDataError.noDate(lines[0]) }
        return list
    }

    private enum Column { case type, start, minutes, distance, calories }

    private static func column(for header: String) -> Column? {
        let name = header.lowercased()
        if name.contains("activity") || name.contains("type") || name.contains("workout") || name == "name" { return .type }
        if name.contains("start") || name.contains("date") || name == "time" { return .start }
        if name.contains("duration") || name.contains("minute") { return .minutes }
        if name.contains("distance") { return .distance }
        if name.contains("calor") || name.contains("energy") || name.contains("kcal") { return .calories }
        return nil
    }

    private static func cells(_ line: String) -> [String] {
        var parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.first == "" { parts.removeFirst() }
        if parts.last == "" { parts.removeLast() }
        return parts
    }

    private static func table(_ lines: [String], timeZone: TimeZone) throws -> [WorkoutPoint] {
        var columns: [Int: Column] = [:]
        var result: [WorkoutPoint] = []
        for line in lines {
            let row = cells(line)
            // Separator row: "--- | ---".
            if row.allSatisfy({ $0.allSatisfy { $0 == "-" || $0 == ":" } }) { continue }
            if columns.isEmpty {
                let found = Dictionary(uniqueKeysWithValues: row.enumerated().compactMap { index, cell in
                    column(for: cell).map { (index, $0) }
                })
                if found.values.contains(.start) {
                    columns = found
                    continue
                }
                // No header: assume the order Shortcuts uses.
                columns = [0: .type, 1: .start, 2: .minutes, 3: .distance, 4: .calories]
            }
            var point = WorkoutPoint(type: "Workout", start: .distantPast)
            var hasStart = false
            for (index, cell) in row.enumerated() {
                switch columns[index] {
                case .type: if !cell.isEmpty { point.type = cell }
                case .start:
                    if let date = HealthDataParser.date(cell, timeZone: timeZone) { point.start = date; hasStart = true }
                case .minutes: point.minutes = minutes(cell)
                case .distance: point.distanceKm = kilometres(cell)
                case .calories: point.calories = number(cell)
                case nil: break
                }
            }
            guard hasStart else { throw WorkoutDataError.noDate(line) }
            result.append(point)
        }
        if result.isEmpty { throw WorkoutDataError.empty }
        return result
    }

    /// "Running 2026-12-28 at 10:58 AM Other Dec 27, 2026 at 9:13 AM …"
    private static func plainList(_ text: String, timeZone: TimeZone) -> [WorkoutPoint] {
        let datePattern = #"(\d{4}-\d{2}-\d{2}|[A-Z][a-z]{2,8} \d{1,2}, \d{4}|\d{1,2}/\d{1,2}/\d{2,4})(,| at)? \d{1,2}:\d{2} ?[AaPp][Mm]"#
        guard let regex = try? NSRegularExpression(pattern: "([A-Za-z][A-Za-z ]*?) (" + datePattern + ")") else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let typeRange = Range(match.range(at: 1), in: text),
                  let dateRange = Range(match.range(at: 2), in: text),
                  let date = HealthDataParser.date(String(text[dateRange]), timeZone: timeZone) else { return nil }
            return WorkoutPoint(type: text[typeRange].trimmingCharacters(in: .whitespaces), start: date)
        }
    }

    static func number(_ text: String) -> Double? {
        let digits = text.replacingOccurrences(of: ",", with: "").prefix { $0.isNumber || $0 == "." || $0 == " " }
        return Double(digits.trimmingCharacters(in: .whitespaces))
    }

    /// Minutes from "114", "114 min", "1:54:00", "54:30" (minutes:seconds) or "1h 54m".
    static func minutes(_ text: String) -> Double? {
        let value = text.lowercased().trimmingCharacters(in: .whitespaces)
        if value.contains(":") {
            let parts = value.split(separator: ":").compactMap { Double($0) }
            if parts.count == 3 { return parts[0] * 60 + parts[1] + parts[2] / 60 }
            if parts.count == 2 { return parts[0] + parts[1] / 60 }
            return nil
        }
        if value.contains("h") {
            let hours = Double(value.components(separatedBy: "h")[0].trimmingCharacters(in: .whitespaces)) ?? 0
            let rest = value.components(separatedBy: "h").dropFirst().joined()
            return hours * 60 + (number(rest.trimmingCharacters(in: .whitespaces)) ?? 0)
        }
        return number(value)
    }

    static func kilometres(_ text: String) -> Double? {
        guard let value = number(text) else { return nil }
        let unit = text.lowercased().filter(\.isLetter)
        switch unit {
        case "mi", "mile", "miles": return value * 1.609344
        case "m", "meter", "meters", "metre", "metres": return value / 1000
        case "yd", "yards": return value * 0.0009144
        default: return value
        }
    }
}

/// Which workouts count for a goal or task: nil/empty = any.
public enum WorkoutFilter {
    public static func matches(_ type: String, filter: String?) -> Bool {
        guard let filter, !filter.isEmpty else { return true }
        return type.compare(filter, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// A goal's Health source beyond the plain metrics: sums over workouts.
public enum WorkoutSource: String, CaseIterable, Sendable {
    case workoutCount, workoutMinutes, workoutDistance

    public var title: String {
        switch self {
        case .workoutCount: "Workouts (count)"
        case .workoutMinutes: "Workouts (minutes)"
        case .workoutDistance: "Workouts (distance)"
        }
    }

    public var unit: String {
        switch self {
        case .workoutCount: "workouts"
        case .workoutMinutes: "min"
        case .workoutDistance: "km"
        }
    }

    /// The value one workout adds (nil: it has no such figure).
    public func value(of workout: WorkoutPoint) -> Double? {
        switch self {
        case .workoutCount: 1
        case .workoutMinutes: workout.minutes
        case .workoutDistance: workout.distanceKm
        }
    }
}

/// "5 workouts · 6 hr 41 min · 30.1 km"
public enum WorkoutSummary {
    public static func text(_ workouts: [WorkoutPoint]) -> String {
        var parts = ["\(workouts.count) workout\(workouts.count == 1 ? "" : "s")"]
        let minutes = workouts.compactMap(\.minutes).reduce(0, +)
        if minutes > 0 { parts.append(duration(minutes)) }
        let km = workouts.compactMap(\.distanceKm).reduce(0, +)
        if km > 0 { parts.append("\(km.formatted(.number.precision(.fractionLength(0...1)))) km") }
        return parts.joined(separator: " · ")
    }

    public static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        if total < 60 { return "\(total) min" }
        return total % 60 == 0 ? "\(total / 60) hr" : "\(total / 60) hr \(total % 60) min"
    }
}
