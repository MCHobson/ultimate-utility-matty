import Foundation
import TrackerCore

/// Reminder settings, stored in UserDefaults.
enum ReminderSettingsStore {
    static let hourKey = "reminder.allDayHour"
    static let minuteKey = "reminder.allDayMinute"
    static let timerCheckKey = "reminder.timerCheck"

    static var settings: ReminderSettings {
        let defaults = UserDefaults.standard
        return ReminderSettings(
            allDayHour: defaults.object(forKey: hourKey) as? Int ?? 9,
            allDayMinute: defaults.object(forKey: minuteKey) as? Int ?? 0,
            timerCheck: defaults.object(forKey: timerCheckKey) as? Bool ?? true)
    }
}
