import ShellCore
import SwiftUI
import TrackerCore

/// Phase 0 placeholder for Today: shows build info and whether the App Group
/// (storage shared with the widget) works on this install.
struct DiagnosticsView: View {
    private let heartbeat = AppGroupHeartbeat.shared()

    var body: some View {
        List {
            Section {
                Text("The Today screen is designed last, once tasks, goals and habits are built. For now this page shows build details.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HealthCheckSection()
            Section("Build") {
                LabeledContent("App", value: AppIdentity.displayName)
                LabeledContent("Version", value: Bundle.main.versionString)
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "—")
            }
            Section {
                LabeledContent("App Group", value: heartbeat == nil ? "Unavailable" : "Available")
                LabeledContent("Last opened") {
                    if let date = heartbeat?.lastAppOpen {
                        Text(date, format: .dateTime.hour().minute().second())
                    } else {
                        Text("—")
                    }
                }
            } header: {
                Text("Shared storage")
            } footer: {
                Text("Add the Utility widget to your Home Screen. If it shows the same \"last opened\" time, the App Group works with this install.")
            }
            Section("Habit rules") {
                LabeledContent("Badge after", value: "\(HabitThresholds.default.badgeStreak) in a row")
                LabeledContent("Grace pass every", value: "\(HabitThresholds.default.gracePassInterval) in a row")
            }
        }
        .accessibilityIdentifier("screen.today")
    }
}

extension Bundle {
    var versionString: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
