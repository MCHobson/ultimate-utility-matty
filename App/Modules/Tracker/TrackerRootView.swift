import SwiftData
import SwiftUI

enum TrackerTab: String, CaseIterable, Identifiable {
    case today, tasks, goals, habits, insights

    var id: String { rawValue }

    init(screen: String?) {
        self = screen.flatMap(TrackerTab.init(rawValue:)) ?? .today
    }

    var title: String { rawValue.capitalized }

    var systemImage: String {
        switch self {
        case .today: "sun.max"
        case .tasks: "checklist"
        case .goals: "target"
        case .habits: "flame"
        case .insights: "chart.xyaxis.line"
        }
    }

    var phase: String {
        switch self {
        case .tasks: "Phase 1"
        case .goals: "Phase 2"
        case .habits: "Phase 4"
        case .insights: "Phase 5"
        case .today: "Phase 6"
        }
    }
}

struct TrackerRootView: View {
    @State private var selection: TrackerTab
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    init(initialTab: TrackerTab) {
        _selection = State(initialValue: initialTab)
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(TrackerTab.allCases) { tab in
                NavigationStack {
                    screen(for: tab)
                        .navigationTitle(tab.title)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    RunningTimerBar()
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                .tag(tab)
                .accessibilityIdentifier("tab.\(tab.rawValue)")
            }
        }
        // Repeating tasks move past missed occurrences on launch and on return.
        .task { RecurrenceSync.catchUp(in: modelContext) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { RecurrenceSync.catchUp(in: modelContext) }
        }
    }

    @ViewBuilder
    private func screen(for tab: TrackerTab) -> some View {
        switch tab {
        case .today:
            // Today is designed last (PLAN.md Phase 6), once the pieces exist.
            DiagnosticsView()
        case .tasks:
            TasksView()
        case .goals:
            GoalsView()
        case .habits:
            HabitsView()
        default:
            ContentUnavailableView(
                "Coming in \(tab.phase)",
                systemImage: tab.systemImage,
                description: Text("This screen is a placeholder.")
            )
        }
    }
}
