import SwiftData
import SwiftUI
import TrackerCore

/// The "Time" section for a task or goal: timer, total and entries.
struct TimeSection: View {
    enum Owner {
        case task(TaskItem)
        /// `includeTasks`: also list entries logged on the goal's tasks.
        case goal(Goal, includeTasks: Bool)
    }

    let owner: Owner
    /// Overrides the total, e.g. a goal's total that includes child goals.
    var total: TimeInterval?
    /// Opens the time entry form. The screen presents it, not this section:
    /// a sheet attached inside a list row is dropped when the row redraws.
    let onEdit: (TimeEntryEditorTarget) -> Void

    @Environment(\.modelContext) private var modelContext

    private var entries: [TimeEntry] {
        switch owner {
        case .task(let task):
            return (task.timeEntries ?? []).sorted { $0.start > $1.start }
        case .goal(let goal, let includeTasks):
            let fromTasks = includeTasks ? (goal.tasks ?? []).flatMap { $0.timeEntries ?? [] } : []
            return ((goal.timeEntries ?? []) + fromTasks).sorted { $0.start > $1.start }
        }
    }

    private var runningEntry: TimeEntry? {
        switch owner {
        case .task(let task): TimerActions.runningEntry(for: task)
        case .goal(let goal, _): TimerActions.runningEntry(for: goal)
        }
    }

    var body: some View {
        let entries = self.entries
        Section {
            TimelineView(.periodic(from: .now, by: runningEntry == nil ? 3600 : 1)) { timeline in
                let now = timeline.date
                LabeledContent("Total logged") {
                    Text(DurationText.short(total ?? TimeTotals.total(entries.map(\.snapshot), now: now)))
                        .monospacedDigit()
                }
                .accessibilityIdentifier("time.total")
            }

            if let running = runningEntry {
                Button("Stop timer", systemImage: "stop.circle") {
                    withAnimation(.snappy) { TimerActions.stop(running) }
                }
                .accessibilityIdentifier("time.toggle")
            } else {
                Button("Start timer", systemImage: "play.circle") {
                    withAnimation(.snappy) { start() }
                }
                .accessibilityIdentifier("time.toggle")
            }
            Button("Log time", systemImage: "plus.circle") {
                onEdit(.new(newTarget))
            }

            ForEach(entries.prefix(30)) { entry in
                Button {
                    onEdit(.existing(entry))
                } label: {
                    TimeEntryRow(entry: entry, showsTarget: showsTargets)
                }
                .tint(.primary)
            }
            .onDelete { offsets in
                let shown = Array(entries.prefix(30))
                for index in offsets { modelContext.delete(shown[index]) }
            }
        } header: {
            Text("Time")
        }
    }

    private var showsTargets: Bool {
        if case .goal(_, true) = owner { return true }
        return false
    }

    private var newTarget: TimeEntryEditorTarget.NewTarget {
        switch owner {
        case .task(let task): .task(task)
        case .goal(let goal, _): .goal(goal)
        }
    }

    private func start() {
        switch owner {
        case .task(let task): TimerActions.start(task: task, in: modelContext)
        case .goal(let goal, _): TimerActions.start(goal: goal, in: modelContext)
        }
    }
}

struct TimeEntryRow: View {
    let entry: TimeEntry
    var showsTarget = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.start.formatted(date: .abbreviated, time: .shortened))
                if showsTarget, let task = entry.task {
                    Text(task.title).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if entry.end == nil {
                Text("Running")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
            } else {
                Text(DurationText.short(entry.snapshot.duration(now: Date())))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
