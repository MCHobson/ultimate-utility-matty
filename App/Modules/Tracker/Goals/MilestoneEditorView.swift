import SwiftData
import SwiftUI
import TrackerCore

enum MilestoneEditorTarget: Identifiable {
    case new(goal: Goal)
    case existing(Milestone)

    var id: String {
        switch self {
        case .new(let goal): "new-\(goal.id.uuidString)"
        case .existing(let milestone): milestone.id.uuidString
        }
    }
}

struct MilestoneEditorView: View {
    let target: MilestoneEditorTarget
    var onDeleted: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var notes: String
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var autoComplete: Bool
    @State private var weight: Double
    @State private var checkpointText: String
    @State private var confirmingDelete = false

    init(target: MilestoneEditorTarget, onDeleted: @escaping () -> Void = {}) {
        self.target = target
        self.onDeleted = onDeleted
        let defaultDue = Calendar.current.date(byAdding: .month, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        switch target {
        case .new:
            _title = State(initialValue: "")
            _notes = State(initialValue: "")
            _hasDueDate = State(initialValue: false)
            _dueDate = State(initialValue: defaultDue)
            _autoComplete = State(initialValue: true)
            _weight = State(initialValue: 1)
            _checkpointText = State(initialValue: "")
        case .existing(let milestone):
            _title = State(initialValue: milestone.title)
            _notes = State(initialValue: milestone.notes)
            _hasDueDate = State(initialValue: milestone.dueDate != nil)
            _dueDate = State(initialValue: milestone.dueDate ?? defaultDue)
            _autoComplete = State(initialValue: milestone.autoComplete)
            _weight = State(initialValue: milestone.weight)
            _checkpointText = State(initialValue: milestone.checkpointValue.map { $0.formatted(.number.grouping(.never)) } ?? "")
        }
    }

    private var checkpointValue: Double? {
        Double(checkpointText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    private var supportsCheckpoint: Bool {
        goal?.measurement == .targetValue || goal?.measurement == .numeric
    }

    /// Typed title, or "Reach 205 lbs" from the value when left empty.
    private var finalTitle: String {
        if !trimmedTitle.isEmpty { return trimmedTitle }
        guard supportsCheckpoint, let value = checkpointValue, let goal else { return "" }
        let amount = GoalSummaryText.formatted(value, unit: goal.unit)
        return goal.measurement == .numeric ? "\(amount) logged" : "Reach \(amount)"
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var goal: Goal? {
        switch target {
        case .new(let goal): goal
        case .existing(let milestone): milestone.goal
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .accessibilityIdentifier("milestone.title")
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("milestone.notes")
                }
                Section {
                    Toggle("Due date", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }
                if supportsCheckpoint, let goal {
                    Section {
                        HStack {
                            Text("Completes at")
                            NumberField(goal.measurement == .numeric ? "Total" : "Value", text: $checkpointText)
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("milestone.checkpoint")
                            if !goal.unit.isEmpty { Text(goal.unit).foregroundStyle(.secondary) }
                        }
                    } footer: {
                        Text(goal.measurement == .numeric
                             ? "Completes when the goal's running total reaches this. Leave empty to complete it from its tasks instead."
                             : "Completes the first time you log this value or better. Leave empty to complete it from its tasks instead.")
                    }
                }
                if !(supportsCheckpoint && checkpointValue != nil) {
                    Section {
                        Toggle("Complete automatically", isOn: $autoComplete)
                    } footer: {
                        Text("When on, the milestone completes once all its tasks and short-term goals are done.")
                    }
                }
                if goal?.measurement == .milestoneBased {
                    Section {
                        Stepper(value: $weight, in: 0.5...10, step: 0.5) {
                            LabeledContent("Weight", value: weight.formatted())
                        }
                    } footer: {
                        Text("How much this milestone counts toward the goal compared with the others. 1 = equal share.")
                    }
                }
                if case .existing = target {
                    Section {
                        Button("Delete milestone", role: .destructive) { confirmingDelete = true }
                    } footer: {
                        Text("Its tasks and short-term goals are kept and unlinked.")
                    }
                }
            }
            .navigationTitle(isNew ? "New milestone" : "Edit milestone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(finalTitle.isEmpty)
                }
            }
            .confirmationDialog("Delete this milestone?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete milestone", role: .destructive) {
                    if case .existing(let milestone) = target { modelContext.delete(milestone) }
                    dismiss()
                    onDeleted()
                }
            }
        }
    }

    private var isNew: Bool {
        if case .new = target { return true }
        return false
    }

    private func save() {
        let milestone: Milestone
        switch target {
        case .new(let goal):
            milestone = Milestone(title: finalTitle, order: goal.milestones?.count ?? 0)
            modelContext.insert(milestone)
            milestone.goal = goal
        case .existing(let existing):
            milestone = existing
        }
        milestone.title = finalTitle
        milestone.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        milestone.checkpointValue = supportsCheckpoint ? checkpointValue : nil
        milestone.dueDate = hasDueDate ? dueDate : nil
        milestone.autoComplete = autoComplete
        milestone.weight = weight
        dismiss()
    }
}
