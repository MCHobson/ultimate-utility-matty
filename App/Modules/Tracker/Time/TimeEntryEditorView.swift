import SwiftData
import SwiftUI
import TrackerCore

enum TimeEntryEditorTarget: Identifiable {
    enum NewTarget {
        case task(TaskItem)
        case goal(Goal)
    }

    case new(NewTarget)
    case existing(TimeEntry)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let entry): entry.id.uuidString
        }
    }
}

/// Log time by hand, or fix an entry (including a forgotten running timer).
struct TimeEntryEditorView: View {
    let target: TimeEntryEditorTarget

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var start: Date
    @State private var end: Date
    @State private var stillRunning: Bool
    @State private var taskID: UUID?

    init(target: TimeEntryEditorTarget) {
        self.target = target
        let now = Date()
        switch target {
        case .new:
            _start = State(initialValue: now.addingTimeInterval(-3600))
            _end = State(initialValue: now)
            _stillRunning = State(initialValue: false)
            _taskID = State(initialValue: nil)
        case .existing(let entry):
            _start = State(initialValue: entry.start)
            _end = State(initialValue: entry.end ?? now)
            _stillRunning = State(initialValue: entry.end == nil)
            _taskID = State(initialValue: entry.task?.id)
        }
    }

    private var isNew: Bool {
        if case .new = target { return true }
        return false
    }

    /// For goals: the goal's tasks, so time can be logged against one of them.
    private var goalTasks: [TaskItem] {
        switch target {
        case .new(.goal(let goal)): (goal.tasks ?? []).sorted { $0.title < $1.title }
        default: []
        }
    }

    private var problem: ManualEntryProblem? {
        stillRunning ? nil : TimerRules.problem(start: start, end: end, now: Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                if isNew {
                    Section("Duration ending now") {
                        HStack {
                            ForEach([15, 30, 60, 120], id: \.self) { minutes in
                                Button(minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h") {
                                    end = Date()
                                    start = end.addingTimeInterval(-Double(minutes) * 60)
                                }
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }

                Section {
                    DatePicker("Start", selection: $start)
                    if case .existing(let entry) = target, entry.end == nil {
                        Toggle("Still running", isOn: $stillRunning.animation())
                    }
                    if !stillRunning {
                        DatePicker("End", selection: $end)
                        LabeledContent("Duration", value: DurationText.short(max(0, end.timeIntervalSince(start))))
                    }
                } footer: {
                    if let problem {
                        Text(problem.message).foregroundStyle(.red)
                    }
                }

                if !goalTasks.isEmpty {
                    Picker("Task", selection: $taskID) {
                        Text("None (on the goal)").tag(UUID?.none)
                        ForEach(goalTasks) { task in
                            Text(task.title).tag(Optional(task.id))
                        }
                    }
                }

                if case .existing(let entry) = target {
                    Section {
                        Button("Delete entry", role: .destructive) {
                            modelContext.delete(entry)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Log time" : "Edit time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(problem != nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        switch target {
        case .new(let owner):
            let entry = TimeEntry(start: start, end: end)
            modelContext.insert(entry)
            switch owner {
            case .task(let task):
                entry.task = task
            case .goal(let goal):
                if let task = goalTasks.first(where: { $0.id == taskID }) {
                    entry.task = task
                } else {
                    entry.goal = goal
                }
            }
        case .existing(let entry):
            entry.start = start
            entry.end = stillRunning ? nil : end
        }
        dismiss()
    }
}
