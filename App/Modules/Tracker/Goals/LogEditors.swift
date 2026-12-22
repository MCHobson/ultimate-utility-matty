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
