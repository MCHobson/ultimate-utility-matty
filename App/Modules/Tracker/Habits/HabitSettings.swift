import Foundation
import TrackerCore

/// Habit thresholds (rule e): stored as settings, 5 and 8 by default.
enum HabitSettings {
    static let badgeKey = "habit.badgeStreak"
    static let passKey = "habit.gracePassInterval"

    static var thresholds: HabitThresholds {
        let defaults = UserDefaults.standard
        let badge = defaults.object(forKey: badgeKey) as? Int ?? HabitThresholds.default.badgeStreak
        let pass = defaults.object(forKey: passKey) as? Int ?? HabitThresholds.default.gracePassInterval
        return HabitThresholds(badgeStreak: badge, gracePassInterval: pass, maxGracePasses: 1)
    }
}

extension PeriodProgress {
    /// "1 of 3 this week" / "2 of 4 this month".
    var text: String {
        let days = period.duration / 86_400
        let round = days > 8 ? "this month" : days > 1.5 ? "this week" : "today"
        return "\(done) of \(target) \(round)"
    }
}
