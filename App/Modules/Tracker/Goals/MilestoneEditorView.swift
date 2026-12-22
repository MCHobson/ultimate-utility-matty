import SwiftData
import SwiftUI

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
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var autoComplete: Bool
    @State private var weight: Double
    @State private var confirmingDelete = false

    init(target: MilestoneEditorTarget, onDeleted: @escaping () -> Void = {}) {
        self.target = target
        self.onDeleted = onDeleted
        let defaultDue = Calendar.current.date(byAdding: .month, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        switch target {
        case .new:
            _title = State(initialValue: "")
            _hasDueDate = State(initialValue: false)
            _dueDate = State(initialValue: defaultDue)
            _autoComplete = State(initialValue: true)
            _weight = State(initialValue: 1)
        case .existing(let milestone):
            _title = State(initialValue: milestone.title)
            _hasDueDate = State(initialValue: milestone.dueDate != nil)
            _dueDate = State(initialValue: milestone.dueDate ?? defaultDue)
            _autoComplete = State(initialValue: milestone.autoComplete)
            _weight = State(initialValue: milestone.weight)
        }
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
                TextField("Title", text: $title)
                    .accessibilityIdentifier("milestone.title")
                Section {
                    Toggle("Due date", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }
                Section {
                    Toggle("Complete automatically", isOn: $autoComplete)
                } footer: {
                    Text("When on, the milestone completes once all its tasks and short-term goals are done.")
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
                    Button("Save") { save() }.disabled(trimmedTitle.isEmpty)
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
            milestone = Milestone(title: trimmedTitle, order: goal.milestones?.count ?? 0)
            modelContext.insert(milestone)
            milestone.goal = goal
        case .existing(let existing):
            milestone = existing
        }
        milestone.title = trimmedTitle
        milestone.dueDate = hasDueDate ? dueDate : nil
        milestone.autoComplete = autoComplete
        milestone.weight = weight
        dismiss()
    }
}
