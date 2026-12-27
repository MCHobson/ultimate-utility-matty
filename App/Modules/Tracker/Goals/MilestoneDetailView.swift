import SwiftData
import SwiftUI
import TrackerCore

struct MilestoneDetailView: View {
    let milestone: Milestone

    @Environment(\.dismiss) private var dismiss
    @State private var milestoneEditor: MilestoneEditorTarget?
    @State private var goalEditor: GoalEditorTarget?
    @State private var taskEditor: TaskEditorTarget?

    var body: some View {
        if milestone.isDeleted || milestone.modelContext == nil {
            ContentUnavailableView("Milestone deleted", systemImage: "trash")
        } else {
            content
        }
    }

    private var content: some View {
        GoalGraphReader { graph in
            let dateContext = DateContext.current
            let progress = milestone.snapshot.map { ProgressEngine.progress(of: $0, in: graph, context: dateContext) }

            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if let goal = milestone.goal {
                            Label(goal.title, systemImage: "arrow.turn.left.up")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let progress {
                            ProgressView(value: progress.fraction)
                                .tint(progress.isComplete ? .green : .blue)
                            Text(progress.isComplete
                                 ? "Complete"
                                 : "\(Int((progress.fraction * 100).rounded(.down)))% · \(milestone.checkpointText(in: graph) ?? MilestoneRow.contents(of: milestone))")
                                .font(.caption)
                                .foregroundStyle(progress.isComplete ? .green : .secondary)
                        }
                        if let dueDate = milestone.dueDate {
                            Text("Due \(dueDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("milestone.overview")

                    Toggle("Mark complete", isOn: Binding(
                        get: { milestone.completedAt != nil },
                        set: { milestone.completedAt = $0 ? Date() : nil }
                    ))
                } footer: {
                    Text(milestone.checkpointValue != nil
                         ? "Completes when a logged value reaches it, or mark it complete yourself."
                         : milestone.autoComplete
                         ? "Completes automatically when everything below is done, or mark it complete yourself."
                         : "Mark it complete yourself when you reach it.")
                }

                Section("Short-term goals") {
                    ForEach((milestone.childGoals ?? []).sorted { $0.createdAt < $1.createdAt }) { child in
                        GoalLinkRow(goal: child, graph: graph, dateContext: dateContext, opensAsSheet: true)
                    }
                    Button("Add short-term goal", systemImage: "plus") {
                        goalEditor = .new(horizon: .shortTerm, parent: .milestone(milestone.id))
                    }
                }

                Section("Tasks") {
                    LinkedTaskRows(tasks: milestone.tasks ?? [], dateContext: dateContext) { task in
                        taskEditor = .existing(task)
                    }
                    Button("Add task", systemImage: "plus") {
                        taskEditor = .new(link: .milestone(milestone.id))
                    }
                    .accessibilityIdentifier("milestone.addTask")
                }
            }
            .navigationTitle(milestone.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { milestoneEditor = .existing(milestone) }
            }
        }
        .sheet(item: $milestoneEditor) { target in
            MilestoneEditorView(target: target) { dismiss() }
        }
        .sheet(item: $goalEditor) { target in
            GoalEditorView(target: target)
        }
        .sheet(item: $taskEditor) { target in
            TaskEditorView(target: target)
        }
    }
}
