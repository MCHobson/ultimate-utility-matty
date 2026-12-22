import SwiftData
import SwiftUI
import TrackerCore

struct GoalDetailView: View {
    let goal: Goal

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var goalEditor: GoalEditorTarget?
    @State private var milestoneEditor: MilestoneEditorTarget?
    @State private var taskEditor: TaskEditorTarget?
    @State private var loggingEntry = false
    @State private var loggingTime = false

    var body: some View {
        if goal.isDeleted || goal.modelContext == nil {
            ContentUnavailableView("Goal deleted", systemImage: "trash")
        } else {
            content
        }
    }

    private var content: some View {
        GoalGraphReader { graph in
            let dateContext = DateContext.current
            let progress = ProgressEngine.progress(of: goal.id, in: graph, context: dateContext)
            let pace = ProgressEngine.pace(of: goal.snapshot, progress: progress, context: dateContext)

            List {
                Section {
                    overview(progress: progress, pace: pace)
                }
                if goal.measurement == .numeric || goal.measurement == .targetValue {
                    entriesSection
                }
                if goal.measurement == .duration {
                    timeSection(graph: graph, now: dateContext.now)
                }
                if goal.horizon == .longTerm {
                    milestonesSection(graph: graph, dateContext: dateContext)
                    childGoalsSection(graph: graph, dateContext: dateContext)
                }
                tasksSection(dateContext: dateContext)
                if !goal.notes.isEmpty {
                    Section("Notes") { Text(goal.notes) }
                }
            }
            .navigationTitle(goal.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { goalEditor = .existing(goal) }
            }
        }
        .sheet(item: $goalEditor) { target in
            GoalEditorView(target: target) { dismiss() }
        }
        .sheet(item: $milestoneEditor) { target in
            MilestoneEditorView(target: target)
        }
        .sheet(item: $taskEditor) { target in
            TaskEditorView(target: target)
        }
        .sheet(isPresented: $loggingEntry) {
            ProgressEntryEditorView(goal: goal)
        }
        .sheet(isPresented: $loggingTime) {
            TimeEntryEditorView(goal: goal)
        }
    }

    private func overview(progress: GoalProgress, pace: GoalPace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let path = goal.parentPath {
                Label(path, systemImage: "arrow.turn.left.up")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(goal.horizon.title) · \(goal.measurement.title)")
                .font(.caption)
                .foregroundStyle(.secondary)
            GoalProgressSummary(goal: goal, progress: progress, pace: pace)
            if let dueDate = goal.dueDate {
                Text("Due \(dueDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("goal.overview")
    }

    // MARK: Logs

    private var entriesSection: some View {
        let entries = (goal.entries ?? []).sorted { $0.date > $1.date }
        return Section {
            Button(goal.measurement == .numeric ? "Log amount" : "Log current value", systemImage: "plus.circle") {
                loggingEntry = true
            }
            ForEach(entries.prefix(20)) { entry in
                HStack {
                    Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                    if !entry.note.isEmpty {
                        Text(entry.note).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text((goal.measurement == .numeric && entry.value > 0 ? "+" : "")
                         + GoalSummaryText.formatted(entry.value, unit: goal.unit))
                        .monospacedDigit()
                }
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(entries[index]) }
            }
        } header: {
            Text("Log")
        }
    }

    private func timeSection(graph: GoalGraph, now: Date) -> some View {
        let hours = ProgressEngine.loggedSeconds(under: goal.id, in: graph, now: now) / 3600
        let direct = goal.timeEntries ?? []
        let fromTasks = (goal.tasks ?? []).flatMap { $0.timeEntries ?? [] }
        let entries = (direct + fromTasks).sorted { $0.start > $1.start }
        return Section {
            Button("Log time", systemImage: "plus.circle") { loggingTime = true }
            LabeledContent("Total logged", value: String(format: "%.1f h", hours))
            ForEach(entries.prefix(20)) { entry in
                HStack {
                    VStack(alignment: .leading) {
                        Text(entry.start.formatted(date: .abbreviated, time: .omitted))
                        if let task = entry.task {
                            Text(task.title).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(Duration.seconds(entry.snapshot.duration(now: now))
                        .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                        .monospacedDigit()
                }
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(entries[index]) }
            }
        } header: {
            Text("Time")
        }
    }

    // MARK: Structure

    private func milestonesSection(graph: GoalGraph, dateContext: DateContext) -> some View {
        Section {
            ForEach(goal.sortedMilestones) { milestone in
                NavigationLink {
                    MilestoneDetailView(milestone: milestone)
                } label: {
                    MilestoneRow(milestone: milestone, graph: graph, dateContext: dateContext)
                }
            }
            .onDelete { offsets in
                let milestones = goal.sortedMilestones
                for index in offsets { modelContext.delete(milestones[index]) }
            }
            Button("Add milestone", systemImage: "plus") {
                milestoneEditor = .new(goal: goal)
            }
            .accessibilityIdentifier("goal.addMilestone")
        } header: {
            Text("Milestones")
        } footer: {
            if goal.measurement == .milestoneBased {
                Text("This goal's progress comes from its milestones.")
            }
        }
    }

    private func childGoalsSection(graph: GoalGraph, dateContext: DateContext) -> some View {
        Section("Short-term goals") {
            ForEach((goal.childGoals ?? []).sorted { $0.createdAt < $1.createdAt }) { child in
                GoalLinkRow(goal: child, graph: graph, dateContext: dateContext)
            }
            Button("Add short-term goal", systemImage: "plus") {
                goalEditor = .new(horizon: .shortTerm, parent: .goal(goal.id))
            }
        }
    }

    private func tasksSection(dateContext: DateContext) -> some View {
        Section("Tasks") {
            LinkedTaskRows(tasks: goal.tasks ?? [], dateContext: dateContext) { task in
                taskEditor = .existing(task)
            }
            Button("Add task", systemImage: "plus") {
                taskEditor = .new(link: .goal(goal.id))
            }
            .accessibilityIdentifier("goal.addTask")
        }
    }
}

/// Tasks linked to a goal or milestone: open first, then completed.
struct LinkedTaskRows: View {
    let tasks: [TaskItem]
    let dateContext: DateContext
    let onOpen: (TaskItem) -> Void

    var body: some View {
        let groups = TaskSections.group(tasks.map(\.snapshot), in: dateContext)
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ForEach(groups.flatMap(\.tasks)) { snapshot in
            if let task = byID[snapshot.id] {
                TaskRow(task: task, dateContext: dateContext) {
                    withAnimation(.snappy) { task.toggleCompleted() }
                } onOpen: {
                    onOpen(task)
                }
            }
        }
    }
}

struct MilestoneRow: View {
    let milestone: Milestone

    /// "1 short-term goal · 2 of 3 tasks", or "Nothing added yet".
    static func contents(of milestone: Milestone) -> String {
        let goals = milestone.childGoals?.count ?? 0
        let tasks = milestone.tasks ?? []
        let doneTasks = tasks.filter(\.isCompleted).count
        var parts: [String] = []
        if goals > 0 { parts.append("\(goals) short-term goal\(goals == 1 ? "" : "s")") }
        if !tasks.isEmpty { parts.append("\(doneTasks) of \(tasks.count) task\(tasks.count == 1 ? "" : "s")") }
        return parts.isEmpty ? "Nothing added yet" : parts.joined(separator: " · ")
    }
    let graph: GoalGraph
    let dateContext: DateContext

    var body: some View {
        let progress = milestone.snapshot.map { ProgressEngine.progress(of: $0, in: graph, context: dateContext) }
        HStack(spacing: 12) {
            Image(systemName: progress?.isComplete == true ? "checkmark.circle.fill" : "flag")
                .foregroundStyle(progress?.isComplete == true ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title)
                HStack(spacing: 8) {
                    Text(MilestoneRow.contents(of: milestone))
                    if let dueDate = milestone.dueDate {
                        Text("Due \(dueDate.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if let progress {
                Text("\(Int((progress.fraction * 100).rounded(.down)))%")
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
