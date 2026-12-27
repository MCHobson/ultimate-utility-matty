import ShellCore
import SwiftData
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
            SampleDataSection()
            BackupSection()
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

/// Load or remove the demo goals, tasks and habits.
struct SampleDataSection: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<TaskItem> { $0.isSample }) private var sampleTasks: [TaskItem]
    @Query(filter: #Predicate<Goal> { $0.isSample }) private var sampleGoals: [Goal]
    @State private var confirmingRemove = false

    private var isLoaded: Bool { !sampleTasks.isEmpty || !sampleGoals.isEmpty }

    var body: some View {
        Section {
            if isLoaded {
                LabeledContent("Loaded", value: "\(sampleGoals.count) goals · \(sampleTasks.count) tasks")
                Button("Remove sample data", role: .destructive) { confirmingRemove = true }
                    .accessibilityIdentifier("sample.remove")
                    .confirmationDialog("Remove sample data?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                        Button("Remove sample data", role: .destructive) { SampleData.remove(from: modelContext) }
                            .accessibilityIdentifier("sample.confirmRemove")
                    } message: {
                        Text("Deletes the sample goals, tasks and categories. Your own tasks linked to them are kept and unlinked; anything you logged directly on a sample goal goes with it.")
                    }
            } else {
                Button("Load sample data") { SampleData.load(into: modelContext) }
                    .accessibilityIdentifier("sample.load")
            }
        } header: {
            Text("Sample data")
        } footer: {
            Text("Example goals, tasks and habits to try the app with. They sit alongside your own and can be removed in one go; your own items are never touched.")
        }
    }
}
