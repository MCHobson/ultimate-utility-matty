import SwiftData
import SwiftUI

/// The bottom tabs: Today, Tracker (goals, tasks, and boxes for Habits and
/// Insights), Notes, and two places saved for later.
enum TrackerTab: String, CaseIterable, Identifiable {
    case today, tracker, notes, tbd1, tbd2

    var id: String { rawValue }

    /// `-screen` launch values; the old tab names open where they live now.
    init(screen: String?) {
        switch screen {
        case "tracker", "tasks", "goals", "habits", "insights", "health": self = .tracker
        case "notes": self = .notes
        case "tbd1": self = .tbd1
        case "tbd2": self = .tbd2
        default: self = .today
        }
    }

    var title: String {
        switch self {
        case .today: "Today"
        case .tracker: "Tracker"
        case .notes: "Notes"
        case .tbd1, .tbd2: "TBD"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "sun.max"
        case .tracker: "checklist"
        case .notes: "note.text"
        case .tbd1, .tbd2: "square.dashed"
        }
    }
}

struct TrackerRootView: View {
    @State private var selection: TrackerTab
    @State private var trackerPath: [TrackerPage]
    @State private var notesPath: [UUID] = []
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    init(screen: String?) {
        _selection = State(initialValue: TrackerTab(screen: screen))
        switch screen {
        case "habits": _trackerPath = State(initialValue: [.habits])
        case "insights": _trackerPath = State(initialValue: [.insights])
        case "health": _trackerPath = State(initialValue: [.health])
        default: _trackerPath = State(initialValue: [])
        }
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(TrackerTab.allCases) { tab in
                stack(for: tab)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        RunningTimerBar()
                    }
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
                    .accessibilityIdentifier("tab.\(tab.rawValue)")
            }
        }
        // Repeating tasks move past missed occurrences on launch and on return.
        .task {
            RecurrenceSync.catchUp(in: modelContext)
            WorkoutStore.sync(in: modelContext)
            NotificationService.shared.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                RecurrenceSync.catchUp(in: modelContext)
                WorkoutStore.sync(in: modelContext)
            }
            // Re-plan reminders on return and on the way out (PLAN.md §3: a
            // rolling window, refilled on app open and on data changes).
            if phase != .inactive { NotificationService.shared.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            NotificationService.shared.refresh()
        }
    }

    @ViewBuilder
    private func stack(for tab: TrackerTab) -> some View {
        switch tab {
        case .today:
            NavigationStack {
                // Today is designed last (PLAN.md Phase 6), once the pieces exist.
                DiagnosticsView().navigationTitle(tab.title)
            }
        case .tracker:
            NavigationStack(path: $trackerPath) {
                TrackerHomeView { trackerPath.append($0) }
                    .navigationTitle(tab.title)
                    .navigationDestination(for: TrackerPage.self) { page in
                        switch page {
                        case .habits: HabitsView().navigationTitle("Habits")
                        case .insights: InsightsView().navigationTitle("Insights")
                        case .health: HealthView().navigationTitle("Health")
                        }
                    }
            }
        case .notes:
            NavigationStack(path: $notesPath) {
                NotesView(path: $notesPath)
                    .navigationTitle(tab.title)
            }
        case .tbd1, .tbd2:
            NavigationStack {
                PlaceholderTabView(title: "TBD", message: "This tab is saved for a future utility.",
                                   systemImage: "square.dashed")
                    .navigationTitle(tab.title)
            }
        }
    }
}
