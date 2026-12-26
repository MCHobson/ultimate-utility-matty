import Foundation

/// Rules for values logged from outside the app (Shortcuts automations).
public enum GoalLogRules {
    /// An automation that runs daily (or twice) shouldn't add the same reading
    /// again: skip it when that day already has an entry with the same value.
    public static func isDuplicate(value: Double, at date: Date, existing: [ProgressEntrySnapshot],
                                   calendar: Calendar, tolerance: Double = 0.05) -> Bool {
        existing.contains { calendar.isDate($0.date, inSameDayAs: date) && abs($0.value - value) <= tolerance }
    }

    /// Which goals can take a logged value.
    public static func acceptsValues(_ measurement: GoalMeasurement) -> Bool {
        measurement == .targetValue || measurement == .numeric
    }
}
