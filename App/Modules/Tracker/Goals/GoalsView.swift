import SwiftData
import SwiftUI
import TrackerCore

/// The Goals tab: long-term goals and standalone short-term goals.
struct GoalsView: View {
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @State private var editorTarget: GoalEditorTarget?
    @State private var showArchived = false

    var body: some View {
        GoalGraphReader { graph in
            let dateContext = DateContext.current
            let visible = goals.filter { showArchived || $0.status != .archived }
            let longTerm = visible.filter { $0.horizon == .longTerm }
            let standalone = visible.filter {
                $0.horizon == .shortTerm && $0.parentGoal == nil && $0.parentMilestone == nil
            }

            List {
                if !longTerm.isEmpty {
                    Section("Long-term") {
                        ForEach(longTerm) { goal in
                            GoalLinkRow(goal: goal, graph: graph, dateContext: dateContext)
                        }
                    }
                }
                if !standalone.isEmpty {
                    Section("Short-term") {
                        ForEach(standalone) { goal in
                            GoalLinkRow(goal: goal, graph: graph, dateContext: dateContext)
                        }
                    }
                }
            }
            .overlay {
                if longTerm.isEmpty && standalone.isEmpty {
                    ContentUnavailableView {
                        Label("No goals yet", systemImage: "target")
                    } description: {
                        Text("Tap + to add a goal. Long-term goals can hold milestones, short-term goals and tasks.")
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Toggle("Show archived", isOn: $showArchived)
                } label: {
                    Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Long-term goal") { editorTarget = .new(horizon: .longTerm, parent: .none) }
                    Button("Short-term goal") { editorTarget = .new(horizon: .shortTerm, parent: .none) }
                } label: {
                    Label("Add goal", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editorTarget) { target in
            GoalEditorView(target: target)
        }
    }
}

/// A goal row that opens the goal.
struct GoalLinkRow: View {
    let goal: Goal
    let graph: GoalGraph
    let dateContext: DateContext

    var body: some View {
        let progress = ProgressEngine.progress(of: goal.id, in: graph, context: dateContext)
        let pace = ProgressEngine.pace(of: goal.snapshot, progress: progress, context: dateContext)
        NavigationLink {
            GoalDetailView(goal: goal)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(goal.title).font(.body.weight(.medium))
                    if goal.status != .active {
                        Text(goal.status.rawValue.capitalized)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }
                GoalProgressSummary(goal: goal, progress: progress, pace: pace)
                structureLine
            }
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal.title)
        .accessibilityValue("\(GoalSummaryText.percent(progress)), "
            + GoalSummaryText.summary(measurement: goal.measurement, progress: progress, unit: goal.unit,
                                      frequencyPeriod: goal.frequencyPeriod))
        .accessibilityAddTraits(.isButton)
    }

    /// "3 milestones · 1 short-term goal · 4 tasks"
    @ViewBuilder
    private var structureLine: some View {
        let parts = [
            count(goal.milestones?.count ?? 0, "milestone"),
            count(goal.childGoals?.count ?? 0, "short-term goal"),
            count(goal.tasks?.count ?? 0, "task"),
        ].compactMap { $0 }
        if !parts.isEmpty {
            Text(parts.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func count(_ n: Int, _ noun: String) -> String? {
        n == 0 ? nil : "\(n) \(noun)\(n == 1 ? "" : "s")"
    }
}
