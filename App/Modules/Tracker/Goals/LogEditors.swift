import SwiftData
import SwiftUI
import TrackerCore

/// Log an amount (numeric goals) or a current value (target-value goals).
struct ProgressEntryEditorView: View {
    let goal: Goal

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var valueText = ""
    @State private var date = Date()
    @State private var note = ""

    private var value: Double? { GoalDraft.number(valueText) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(goal.measurement == .numeric ? "Amount" : "Current value", text: $valueText)
                        .accessibilityIdentifier("entry.value")
                    if !goal.unit.isEmpty {
                        LabeledContent("Unit", value: goal.unit)
                    }
                } footer: {
                    Text(goal.measurement == .numeric
                         ? "Added to the total. Use a negative number to subtract."
                         : "Your latest value is what counts.")
                }
                DatePicker("Date", selection: $date)
                TextField("Note (optional)", text: $note)
            }
            .navigationTitle(goal.measurement == .numeric ? "Log amount" : "Log value")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let value else { return }
                        let entry = ProgressEntry(value: value, date: date)
                        entry.note = note
                        modelContext.insert(entry)
                        entry.goal = goal
                        dismiss()
                    }
                    .disabled(value == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Log time by hand on a duration goal, optionally against one of its tasks.
struct TimeEntryEditorView: View {
    let goal: Goal

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var hours = 1
    @State private var minutes = 0
    @State private var endDate = Date()
    @State private var taskID: UUID?

    private var tasks: [TaskItem] {
        (goal.tasks ?? []).sorted { $0.title < $1.title }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Duration") {
                    Stepper(value: $hours, in: 0...24) {
                        LabeledContent("Hours", value: "\(hours)")
                    }
                    Stepper(value: $minutes, in: 0...55, step: 5) {
                        LabeledContent("Minutes", value: "\(minutes)")
                    }
                }
                DatePicker("Finished", selection: $endDate)
                if !tasks.isEmpty {
                    Picker("Task", selection: $taskID) {
                        Text("None (on the goal)").tag(UUID?.none)
                        ForEach(tasks) { task in
                            Text(task.title).tag(Optional(task.id))
                        }
                    }
                }
            }
            .navigationTitle("Log time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let seconds = TimeInterval(hours * 3600 + minutes * 60)
                        let entry = TimeEntry(start: endDate.addingTimeInterval(-seconds), end: endDate)
                        modelContext.insert(entry)
                        if let task = tasks.first(where: { $0.id == taskID }) {
                            entry.task = task
                        } else {
                            entry.goal = goal
                        }
                        dismiss()
                    }
                    .disabled(hours == 0 && minutes == 0)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
