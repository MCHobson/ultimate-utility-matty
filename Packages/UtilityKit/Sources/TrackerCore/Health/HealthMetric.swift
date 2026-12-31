import Foundation

/// Apple Health data the app accepts from Shortcuts ("Save Health data").
public enum HealthMetric: String, Codable, CaseIterable, Sendable {
    case weight, bodyFat, steps, activeEnergy, restingEnergy, dietaryEnergy, protein, carbs, fat, bloodOxygen

    /// How a day's values are kept.
    public enum Kind: Sendable {
        /// One number per day that grows during the day (steps): the latest
        /// value sent for a day replaces the earlier one.
        case dailyTotal
        /// A measurement (weight): the latest reading of the day is kept.
        case reading
        /// A day's average (blood oxygen).
        case dailyAverage
    }

    public var title: String {
        switch self {
        case .weight: "Weight"
        case .bodyFat: "Body fat"
        case .steps: "Steps"
        case .activeEnergy: "Active energy"
        case .restingEnergy: "Resting energy"
        case .dietaryEnergy: "Dietary energy"
        case .protein: "Protein"
        case .carbs: "Carbohydrates"
        case .fat: "Total fat"
        case .bloodOxygen: "Blood oxygen"
        }
    }

    public var unit: String {
        switch self {
        case .weight: "lbs"
        case .bodyFat, .bloodOxygen: "%"
        case .steps: "steps"
        case .activeEnergy, .restingEnergy, .dietaryEnergy: "cal"
        case .protein, .carbs, .fat: "g"
        }
    }

    public var kind: Kind {
        switch self {
        case .weight, .bodyFat: .reading
        case .bloodOxygen: .dailyAverage
        default: .dailyTotal
        }
    }

    /// Decimal places kept.
    public var decimals: Int {
        switch self {
        case .steps, .activeEnergy, .restingEnergy, .dietaryEnergy: 0
        default: 1
        }
    }

    public var systemImage: String {
        switch self {
        case .weight: "scalemass"
        case .bodyFat: "percent"
        case .steps: "figure.walk"
        case .activeEnergy: "flame"
        case .restingEnergy: "bed.double"
        case .dietaryEnergy: "fork.knife"
        case .protein, .carbs, .fat: "leaf"
        case .bloodOxygen: "lungs"
        }
    }

    /// Rounds Shortcuts' long decimals (50.29999999999999 → 50.3) and turns
    /// fractions into percentages (0.25 → 25) for percent metrics.
    public func clean(_ value: Double) -> Double {
        var value = value
        if unit == "%", value > 0, value <= 1 { value *= 100 }
        let scale = pow(10, Double(decimals))
        return (value * scale).rounded() / scale
    }

    /// "8,000 steps", "180.5 lbs", "25%".
    public func format(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...decimals)))
        return unit == "%" ? "\(number)%" : "\(number) \(unit)"
    }
}

/// One dated value.
public struct HealthPoint: Equatable, Sendable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

public enum HealthDataError: Error, Equatable, Sendable {
    case empty
    case countMismatch(values: Int, dates: Int)
    case unreadable(String)

    public var message: String {
        switch self {
        case .empty:
            "No data was sent. Check that the action's Data is set to your Health samples."
        case .countMismatch(let values, let dates):
            "Got \(values) value\(values == 1 ? "" : "s") but \(dates) date\(dates == 1 ? "" : "s"). Send the values and their dates from the same Health samples."
        case .unreadable(let line):
            "Couldn't read “\(line)” as a number or a date."
        }
    }
}

/// Reads the text Shortcuts sends.
///
/// Accepted shapes:
/// - all values, then all dates (or dates first), one per line: the nth value
///   goes with the nth date;
/// - one "value, date" or "date, value" pair per line.
public enum HealthDataParser {
    public static func parse(_ text: String, timeZone: TimeZone = .current) throws -> [HealthPoint] {
        let lines = text
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .components(separatedBy: .newlines)
            .map { withoutLabels($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { throw HealthDataError.empty }

        var values: [Double] = []
        var dates: [Date] = []
        var pairs: [HealthPoint] = []
        for line in lines {
            if let value = number(line) {
                values.append(value)
            } else if let date = date(line, timeZone: timeZone) {
                dates.append(date)
            } else if let pair = pair(line, timeZone: timeZone) {
                pairs.append(pair)
            } else if let found = pairsOnOneLine(line, timeZone: timeZone) {
                pairs.append(contentsOf: found)
            } else {
                throw HealthDataError.unreadable(line)
            }
        }
        if !pairs.isEmpty, values.isEmpty, dates.isEmpty { return pairs }
        guard values.count == dates.count, pairs.isEmpty else {
            throw HealthDataError.countMismatch(values: values.count + pairs.count, dates: dates.count + pairs.count)
        }
        return zip(values, dates).map { HealthPoint(date: $1, value: $0) }
    }

    /// "8000", "1,200.5", "180 lb", "25%".
    static func number(_ text: String) -> Double? {
        var core = text
        while let last = core.last, last.isLetter || last == "%" || last == " " { core.removeLast() }
        if core.range(of: #"^-?\d{1,3}(,\d{3})+(\.\d+)?$"#, options: .regularExpression) != nil {
            core = core.replacingOccurrences(of: ",", with: "")
        }
        guard core.range(of: #"^-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$"#, options: .regularExpression) != nil else { return nil }
        return Double(core)
    }

    static func date(_ text: String, timeZone: TimeZone) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return date }
        let cleaned = text.replacingOccurrences(of: " at ", with: " ")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        for format in ["M/d/yy", "M/d/yyyy", "M/d/yy, h:mm a", "M/d/yyyy, h:mm a", "M/d/yy h:mm a", "M/d/yyyy h:mm a",
                       "yyyy-MM-dd h:mm a", "yyyy-MM-dd", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm",
                       "MMM d, yyyy", "MMM d, yyyy h:mm a", "MMMM d, yyyy", "MMMM d, yyyy h:mm a",
                       "MMM d, yyyy, h:mm a", "MMMM d, yyyy, h:mm a",
                       // "Thu, 24 Dec 2026 00:11:00 -0500" (email style, with its own offset).
                       "EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm:ss Z",
                       "EEE, d MMM yyyy", "d MMM yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: cleaned), formatter.string(from: date).count <= cleaned.count + 1 {
                return date
            }
        }
        return nil
    }

    /// "15871 - Dec 24, 2026 at 12:11 AM 3283 - Dec 25, 2026 at 12:07 AM …":
    /// several "value - date" pairs Shortcuts joined with spaces (or " : ",
    /// " | ", " = ", "; "). Splits before each "<number> - " and reads every
    /// piece as a pair.
    static func pairsOnOneLine(_ text: String, timeZone: TimeZone) -> [HealthPoint]? {
        let marked = text.replacingOccurrences(of: #"\s+(?=-?[\d,]*\.?\d+(?: ?[A-Za-z%]+)? ?[-:|=;] )"#, with: "\n",
                                               options: .regularExpression)
        let pieces = marked.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard pieces.count > 1 else { return nil }
        var points: [HealthPoint] = []
        for piece in pieces {
            guard let point = pair(piece, timeZone: timeZone) else { return nil }
            points.append(point)
        }
        return points
    }

    /// Drops a name before each pair: "Steps - 15871 : Thu, 24 Dec…" →
    /// "15871 : Thu, 24 Dec…". Only letters followed by " - " or ": " and then
    /// a "<number> <separator> " count as a name.
    static func withoutLabels(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"(?:^|(?<=\s))[A-Za-z][A-Za-z ]*? ?[-:] (?=-?[\d,]*\.?\d+(?: ?[A-Za-z%]+)? ?[-:|=;] )"#,
            with: "", options: .regularExpression)
    }

    /// "8000, 12/21/26" or "12/21/26: 8000" or tab-separated.
    static func pair(_ text: String, timeZone: TimeZone) -> HealthPoint? {
        for separator in ["\t", " - ", " : ", ": ", " | ", " = ", ";", ","] {
            let parts = text.components(separatedBy: separator).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 2 else { continue }
            // Try every split point (dates can contain commas themselves).
            for cut in 1..<parts.count {
                let left = parts[..<cut].joined(separator: separator)
                let right = parts[cut...].joined(separator: separator)
                if let value = number(left), let date = date(right, timeZone: timeZone) { return HealthPoint(date: date, value: value) }
                if let date = date(left, timeZone: timeZone), let value = number(right) { return HealthPoint(date: date, value: value) }
            }
        }
        return nil
    }
}

/// How points are kept: one per metric per day.
public enum HealthSeries {
    public struct Day: Equatable, Sendable {
        /// Start of the day (the key).
        public var day: Date
        /// When the kept value was measured (the day itself for date-only data).
        public var date: Date
        public var value: Double
    }

    /// One cleaned value per day. Within one batch the last value for a day
    /// wins (readings: the latest time).
    public static func byDay(_ points: [HealthPoint], metric: HealthMetric, calendar: Calendar) -> [Day] {
        var days: [Date: Day] = [:]
        for point in points {
            let day = calendar.startOfDay(for: point.date)
            let candidate = Day(day: day, date: point.date, value: metric.clean(point.value))
            if let kept = days[day], metric.kind == .reading, kept.date > point.date { continue }
            days[day] = candidate
        }
        return days.values.sorted { $0.day < $1.day }
    }
}
