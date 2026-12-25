import SwiftUI
import TrackerCore
import UIKit
import UserNotifications

/// "Remind me" in the task editor's Due section.
struct ReminderPicker: View {
    @Binding var minutes: Int?
    let hasDueTime: Bool

    var body: some View {
        let choices = hasDueTime ? ReminderChoice.timed : ReminderChoice.allDay
        Picker("Remind me", selection: $minutes) {
            Text("None").tag(Int?.none)
            ForEach(choices, id: \.self) { choice in
                Text(ReminderChoice.title(choice, hasDueTime: hasDueTime)).tag(Optional(choice))
            }
        }
        .accessibilityIdentifier("task.reminder")
        .onChange(of: minutes) { old, new in
            if old == nil && new != nil { NotificationService.shared.requestPermission() }
        }
    }
}

struct ReminderSettingsView: View {
    @AppStorage(ReminderSettingsStore.hourKey) private var hour = 9
    @AppStorage(ReminderSettingsStore.minuteKey) private var minute = 0
    @AppStorage(ReminderSettingsStore.timerCheckKey) private var timerCheck = true
    @State private var status: UNAuthorizationStatus?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("All-day tasks at", selection: time, displayedComponents: .hourAndMinute)
                    Toggle("Check on long timers", isOn: $timerCheck)
                } footer: {
                    Text("Tasks without a time remind you at this time. A timer that has run for \(DurationText.short(TimerRules.forgottenAfter)) sends a reminder asking if it's still running.")
                }
                if status == .denied {
                    Section {
                        Button("Turn on notifications in Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                    } footer: {
                        Text("Notifications are off for Utility, so reminders can't be delivered.")
                    }
                }
            }
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { status = await NotificationService.shared.authorizationStatus() }
            .onDisappear { NotificationService.shared.refresh() }
        }
        .presentationDetents([.medium])
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            hour = parts.hour ?? 9
            minute = parts.minute ?? 0
        }
    }
}
