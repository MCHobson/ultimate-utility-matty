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
