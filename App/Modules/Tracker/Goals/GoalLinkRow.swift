import SwiftUI
import TrackerCore

/// A goal row that opens the goal.
struct GoalLinkRow: View {
    let goal: Goal
    let graph: GoalGraph
    let dateContext: DateContext
    /// Goals inside a goal or milestone open as a pop-up sheet, so the screen
    /// stays one level deep from the tab.
    var opensAsSheet = false

    @State private var showingSheet = false

    var body: some View {
        let progress = ProgressEngine.progress(of: goal.id, in: graph, context: dateContext)
        let pace = ProgressEngine.pace(of: goal.snapshot, progress: progress, context: dateContext)
        Group {
            if opensAsSheet {
                Button { showingSheet = true } label: {
                    HStack {
                        rowContent(progress: progress, pace: pace)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showingSheet) {
                    DetailSheet { GoalDetailView(goal: goal) }
                }
            } else {
                NavigationLink {
                    GoalDetailView(goal: goal)
                } label: {
                    rowContent(progress: progress, pace: pace)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal.title)
        .accessibilityHint(goal.category?.name ?? "")
        .accessibilityValue("\(GoalSummaryText.percent(progress)), "
            + GoalSummaryText.summary(measurement: goal.measurement, progress: progress, unit: goal.unit,
                                      frequencyPeriod: goal.frequencyPeriod))
        .accessibilityAddTraits(.isButton)
    }

    private func rowContent(progress: GoalProgress, pace: GoalPace) -> some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    if let category = goal.category {
                        Circle().fill(category.color).frame(width: 9, height: 9)
                    }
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

/// A detail screen shown as a pop-up sheet, with Done to close it.
struct DetailSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}
