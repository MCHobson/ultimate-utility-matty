import Foundation

extension GoalMeasurement {
    public var title: String {
        switch self {
        case .taskBased: "Task-based"
        case .numeric: "Numeric"
        case .targetValue: "Target value"
        case .frequency: "Frequency"
        case .duration: "Duration"
        case .milestoneBased: "Milestone-based"
        case .habitBased: "Habit-based"
        }
    }

    public var example: String {
        switch self {
        case .taskBased: "Complete 20 assignments"
        case .numeric: "Save $10,000"
        case .targetValue: "Reach 185 lbs"
        case .frequency: "Exercise 3 times a week"
        case .duration: "Study for 100 hours"
        case .milestoneBased: "Earn a certification"
        case .habitBased: "Read every day"
        }
    }

    /// Whether the goal needs a target number entered.
    public var needsTarget: Bool {
        switch self {
        case .numeric, .targetValue, .frequency, .duration: true
        case .taskBased, .milestoneBased, .habitBased: false
        }
    }
}

extension GoalHorizon {
    public var title: String { self == .longTerm ? "Long-term" : "Short-term" }
}

extension GoalPace {
    public var title: String {
        switch self {
        case .ahead: "Ahead"
        case .onTrack: "On track"
        case .behind: "Behind"
        }
    }

    public var symbol: String {
        switch self {
        case .ahead: "▲"
        case .onTrack: "●"
        case .behind: "▼"
        }
    }
}

/// One line describing a goal's progress in its own terms.
public enum GoalSummaryText {
    /// - Parameter unit: free text from the goal, e.g. "$", "lbs", "pages".
    ///   A currency symbol is written before the number, anything else after.
    public static func summary(
        measurement: GoalMeasurement,
        progress: GoalProgress,
        unit: String = "",
        frequencyPeriod: FrequencyPeriod = .week
    ) -> String {
        let current = progress.current, target = progress.target
        switch measurement {
        case .taskBased:
            return "\(number(current)) of \(number(target)) tasks"
        case .numeric:
            if isCurrency(unit) || unit.trimmingCharacters(in: .whitespaces).isEmpty {
                return "\(amount(current, unit)) of \(amount(target, unit))"
            }
            return "\(number(current)) of \(amount(target, unit))"
        case .targetValue:
            return "Now \(amount(current, unit)) · target \(amount(target, unit))"
        case .frequency:
            let times = target == 1 ? "time" : "times"
            return "\(number(current)) of \(number(target)) \(times) this \(frequencyPeriod.rawValue)"
        case .duration:
            return "\(number(current, decimals: 1)) of \(number(target)) hours"
        case .milestoneBased:
            return "\(number(current)) of \(number(target)) milestones"
        case .habitBased:
            return "\(number(current.rounded(.down)))% kept · target \(number(target))%"
        }
    }

    /// "$70", "191 lbs", "12"
    public static func formatted(_ value: Double, unit: String) -> String {
        amount(value, unit)
    }

    public static func percent(_ progress: GoalProgress) -> String {
        "\(Int((progress.fraction * 100).rounded(.down)))%"
    }

    static func amount(_ value: Double, _ unit: String) -> String {
        let trimmed = unit.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return number(value) }
        if isCurrency(trimmed) { return trimmed + number(value) }
        return "\(number(value)) \(trimmed)"
    }

    static func isCurrency(_ unit: String) -> Bool {
        ["$", "€", "£", "¥"].contains(unit.trimmingCharacters(in: .whitespaces))
    }

    /// Whole numbers without decimals, with thousands separators.
    static func number(_ value: Double, decimals: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = value.rounded() == value ? 0 : max(decimals, 1)
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
