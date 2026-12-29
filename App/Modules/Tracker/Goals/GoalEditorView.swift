import SwiftData
import SwiftUI
import TrackerCore

enum GoalParentChoice: Hashable {
    case none
    case goal(UUID)
    case milestone(UUID)
}

enum GoalEditorTarget: Identifiable {
    case new(horizon: GoalHorizon, parent: GoalParentChoice)
    case existing(Goal)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let goal): goal.id.uuidString
        }
    }
}

struct GoalEditorView: View {
    let target: GoalEditorTarget
    var onDeleted: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Goal.createdAt) private var allGoals: [Goal]
    @Query private var allMilestones: [Milestone]
    @Query(sort: \TaskCategory.order) private var categories: [TaskCategory]
    @Query(sort: \Workout.start, order: .reverse) private var workouts: [Workout]

    @State private var draft: GoalDraft
    @State private var confirmingDelete = false

    init(target: GoalEditorTarget, onDeleted: @escaping () -> Void = {}) {
        self.target = target
        self.onDeleted = onDeleted
        switch target {
        case .new(let horizon, let parent): _draft = State(initialValue: GoalDraft(horizon: horizon, parent: parent))
        case .existing(let goal): _draft = State(initialValue: GoalDraft(goal: goal))
        }
    }

    private var existingGoal: Goal? {
        if case .existing(let goal) = target { return goal }
        return nil
    }

    /// A goal holding milestones or short-term goals must stay long-term.
    private var horizonLocked: Bool {
        guard let goal = existingGoal else { return false }
        return !(goal.milestones ?? []).isEmpty || !(goal.childGoals ?? []).isEmpty
    }

    private var parentOptions: [Goal] {
        allGoals.filter { $0.horizon == .longTerm && $0.id != existingGoal?.id && $0.status != .archived }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title)
                        .accessibilityIdentifier("goal.title")
                    TextField("Notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...6)
                    Picker("Category", selection: $draft.categoryID) {
                        Text("None").tag(UUID?.none)
                        ForEach(categories) { category in
                            Text(category.name).tag(UUID?.some(category.id))
                        }
                    }
                    .accessibilityIdentifier("goal.category")
                }

                Section {
                    Picker("Horizon", selection: $draft.horizon) {
                        ForEach(GoalHorizon.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(horizonLocked)
                    .onChange(of: draft.horizon) { _, horizon in
                        if horizon == .longTerm { draft.parent = .none }
                    }
                } footer: {
                    Text(draft.horizon == .longTerm
                         ? "Long-term goals can hold milestones, short-term goals and tasks."
                         : "Short-term goals can stand alone or sit under a long-term goal or milestone.")
                }

                Section {
                    Picker("Measure by", selection: $draft.measurement) {
                        ForEach(GoalMeasurement.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    targetFields
                } header: {
                    Text("Progress")
                } footer: {
                    Text(measurementFooter)
                }

                if draft.measurement == .targetValue || draft.measurement == .numeric {
                    Section {
                        Picker("Track from Health", selection: $draft.healthSource) {
                            Text("Off").tag(String?.none)
                            ForEach(HealthMetric.allCases, id: \.self) { Text($0.title).tag(String?.some($0.rawValue)) }
                            if draft.measurement == .numeric {
                                ForEach(WorkoutSource.allCases, id: \.self) { Text($0.title).tag(String?.some($0.rawValue)) }
                            }
                        }
                        .accessibilityIdentifier("goal.health")
                        .onChange(of: draft.healthSource) { _, source in
                            guard draft.unit.isEmpty, let source else { return }
                            draft.unit = HealthMetric(rawValue: source)?.unit ?? WorkoutSource(rawValue: source)?.unit ?? ""
                        }
                        workoutTypePicker
                        LabeledContent("Milestone grace") {
                            HStack(spacing: 4) {
                                NumberField("0", text: $draft.graceText)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("goal.grace")
                                if !draft.unit.isEmpty {
                                    Text(draft.unit).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Data and milestones")
                    } footer: {
                        Text(healthFooter
                             + "Milestones are live: a reached one un-checks when the value goes back past it by more than the grace (e.g. 3 for 3 lbs of daily ups and downs).")
                    }
                }

                if draft.measurement == .frequency || draft.measurement == .duration {
                    Section {
                        Picker("Count workouts from Health", selection: $draft.healthSource) {
                            Text("Off").tag(String?.none)
                            Text("On").tag(String?.some(draft.measurement == .frequency
                                                        ? WorkoutSource.workoutCount.rawValue
                                                        : WorkoutSource.workoutMinutes.rawValue))
                        }
                        .accessibilityIdentifier("goal.workouts")
                        workoutTypePicker
                    } footer: {
                        Text(draft.measurement == .frequency
                             ? "Each workout sent from Shortcuts counts once, along with linked tasks you complete."
                             : "Workout time sent from Shortcuts adds to the time you log.")
                    }
                }

                Section("Dates") {
                    DatePicker("Start", selection: $draft.startDate, displayedComponents: .date)
                    Toggle("Due date", isOn: $draft.hasDueDate.animation())
                    if draft.hasDueDate {
                        DatePicker("Due", selection: $draft.dueDate, in: draft.startDate..., displayedComponents: .date)
                    }
                }

                if draft.horizon == .shortTerm {
                    Section {
                        Picker("Sits under", selection: $draft.parent) {
                            Text("Nothing (standalone)").tag(GoalParentChoice.none)
                            ForEach(parentOptions) { goal in
                                Text(goal.title).tag(GoalParentChoice.goal(goal.id))
                                ForEach(goal.sortedMilestones) { milestone in
                                    Text("\(goal.title) › \(milestone.title)").tag(GoalParentChoice.milestone(milestone.id))
                                }
                            }
                        }
                    } footer: {
                        Text("Its progress rolls up into what it sits under.")
                    }
                    .onChange(of: draft.parent) { _, parent in
                        // A new short-term goal takes its parent's category.
                        if existingGoal == nil, draft.categoryID == nil {
                            draft.categoryID = parentCategory(parent)
                        }
                    }
                }

                if existingGoal != nil {
                    Section {
                        Picker("Status", selection: $draft.status) {
                            ForEach(GoalStatus.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                    }
                    Section {
                        Button("Delete goal", role: .destructive) { confirmingDelete = true }
                    } footer: {
                        Text("Its milestones and logs are deleted. Its tasks and short-term goals are kept and unlinked.")
                    }
                }
            }
            .navigationTitle(existingGoal == nil ? "New goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!draft.isValid)
                }
            }
            .onAppear {
                if existingGoal == nil, draft.categoryID == nil { draft.categoryID = parentCategory(draft.parent) }
            }
            .confirmationDialog("Delete this goal?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete goal", role: .destructive) { deleteGoal() }
            }
        }
    }

    @ViewBuilder
    private var targetFields: some View {
        switch draft.measurement {
        case .taskBased:
            NumberField("Target tasks (optional)", text: $draft.targetText)
        case .numeric:
            NumberField("Target amount", text: $draft.targetText)
            TextField("Unit, e.g. $ or pages", text: $draft.unit)
        case .targetValue:
            NumberField("Starting value", text: $draft.startText)
            NumberField("Target value", text: $draft.targetText)
            TextField("Unit, e.g. lbs", text: $draft.unit)
        case .frequency:
            NumberField("Times", text: $draft.targetText)
            Picker("Per", selection: $draft.frequencyPeriod) {
                ForEach(FrequencyPeriod.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
        case .duration:
            NumberField("Target hours", text: $draft.targetText)
        case .milestoneBased:
            EmptyView()
        case .habitBased:
            NumberField("Target on-time %", text: $draft.targetText)
        }
    }

    private var measurementFooter: String {
        let example = "e.g. \(draft.measurement.example)."
        switch draft.measurement {
        case .taskBased: return example + " Counts completed tasks linked to this goal, its milestones and short-term goals. Leave the target empty to count all of them."
        case .numeric: return example + " Add up amounts you log."
        case .targetValue: return example + " Uses the latest value you log; works going up or down."
        case .frequency: return example + " Counts linked tasks completed this week or month."
        case .duration: return example + " Adds up time logged on the goal and its tasks."
        case .milestoneBased: return example + " Progress comes from its milestones; add them after saving."
        case .habitBased: return example + " How consistently linked tasks are kept: a repeating task counts each time it comes up, kept if done before the next one is due."
        }
    }

    private var healthFooter: String {
        if let source = draft.healthSource.flatMap(WorkoutSource.init(rawValue:)) {
            return "Adds up \(source.title.lowercased()) sent from Shortcuts since the goal's start date. "
        }
        if let metric = draft.healthSource.flatMap(HealthMetric.init(rawValue:)) {
            return "Values come from Health → \(metric.title); a value logged by hand on a day with Health data is replaced by it. "
        }
        return "Track from Health uses the values sent from Shortcuts instead of logging by hand. "
    }

    /// "Any workout" or one type, for goals following workouts.
    @ViewBuilder
    private var workoutTypePicker: some View {
        if draft.healthSource.flatMap(WorkoutSource.init(rawValue:)) != nil {
            let types = Array(Set(workouts.map(\.type) + [draft.workoutFilter].filter { !$0.isEmpty })).sorted()
            Picker("Workout type", selection: $draft.workoutFilter) {
                Text("Any workout").tag("")
                ForEach(types, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("goal.workoutType")
        }
    }

    private func parentCategory(_ parent: GoalParentChoice) -> UUID? {
        switch parent {
        case .none: nil
        case .goal(let id): allGoals.first { $0.id == id }?.category?.id
        case .milestone(let id): allMilestones.first { $0.id == id }?.goal?.category?.id
        }
    }

    private func save() {
        let goal: Goal
        if let existingGoal {
            goal = existingGoal
        } else {
            goal = Goal(title: draft.trimmedTitle)
            modelContext.insert(goal)
        }
        draft.apply(to: goal, goals: allGoals, milestones: allMilestones, categories: categories)
        dismiss()
    }

    private func deleteGoal() {
        if let existingGoal { modelContext.delete(existingGoal) }
        dismiss()
        onDeleted()
    }
}

/// A text field for numbers, with the decimal keyboard.
struct NumberField: View {
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) {
        self.title = title
        _text = text
    }

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
    }
}

struct GoalDraft {
    var title = ""
    var notes = ""
    var horizon: GoalHorizon
    var measurement: GoalMeasurement
    var targetText = ""
    var startText = ""
    var unit = ""
    var frequencyPeriod: FrequencyPeriod = .week
    var startDate = Calendar.current.startOfDay(for: Date())
    var hasDueDate = false
    var dueDate = Calendar.current.date(byAdding: .month, value: 3, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    var status: GoalStatus = .active
    var parent: GoalParentChoice
    var categoryID: UUID?
    /// `HealthMetric` or `WorkoutSource` raw value.
    var healthSource: String?
    var workoutFilter = ""
    var graceText = ""

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(horizon: GoalHorizon, parent: GoalParentChoice) {
        self.horizon = parent == .none ? horizon : .shortTerm
        self.measurement = horizon == .longTerm && parent == .none ? .milestoneBased : .taskBased
        self.parent = parent
        if measurement == .habitBased { targetText = "80" }
    }

    init(goal: Goal) {
        title = goal.title
        notes = goal.notes
        horizon = goal.horizon
        measurement = goal.measurement
        targetText = goal.targetValue.map(Self.text) ?? ""
        startText = goal.startValue.map(Self.text) ?? ""
        unit = goal.unit
        frequencyPeriod = goal.frequencyPeriod
        startDate = goal.startDate
        hasDueDate = goal.dueDate != nil
        dueDate = goal.dueDate ?? dueDate
        status = goal.status
        categoryID = goal.category?.id
        healthSource = goal.healthMetricRaw
        workoutFilter = goal.workoutFilter
        graceText = goal.milestoneGrace > 0 ? Self.text(goal.milestoneGrace) : ""
        if let milestone = goal.parentMilestone {
            parent = .milestone(milestone.id)
        } else if let parentGoal = goal.parentGoal {
            parent = .goal(parentGoal.id)
        } else {
            parent = .none
        }
    }

    /// Keeps a Health source only where it fits the measurement.
    static func source(_ raw: String?, for measurement: GoalMeasurement) -> String? {
        guard let raw else { return nil }
        let workout = WorkoutSource(rawValue: raw)
        switch measurement {
        case .targetValue: return HealthMetric(rawValue: raw) != nil ? raw : nil
        case .numeric: return raw
        case .frequency: return workout == .workoutCount ? raw : nil
        case .duration: return workout == .workoutMinutes ? raw : nil
        default: return nil
        }
    }

    static func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    static func text(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(value)
    }

    var isValid: Bool {
        guard !trimmedTitle.isEmpty else { return false }
        if measurement.needsTarget || measurement == .habitBased {
            guard let target = Self.number(targetText), target > 0 || measurement == .targetValue else { return false }
        }
        if !targetText.isEmpty && Self.number(targetText) == nil { return false }
        if !startText.isEmpty && Self.number(startText) == nil { return false }
        if !graceText.isEmpty && (Self.number(graceText) ?? -1) < 0 { return false }
        return true
    }

    func apply(to goal: Goal, goals: [Goal], milestones: [Milestone], categories: [TaskCategory] = []) {
        goal.category = categoryID.flatMap { id in categories.first { $0.id == id } }
        let valued = measurement == .targetValue || measurement == .numeric
        goal.healthMetricRaw = Self.source(healthSource, for: measurement)
        goal.workoutFilter = goal.workoutSource == nil ? "" : workoutFilter
        goal.milestoneGrace = valued ? max(Self.number(graceText) ?? 0, 0) : 0
        goal.title = trimmedTitle
        goal.notes = notes
        goal.horizon = horizon
        goal.measurement = measurement
        goal.targetValue = Self.number(targetText)
        goal.startValue = measurement == .targetValue ? Self.number(startText) : nil
        goal.unit = unit.trimmingCharacters(in: .whitespaces)
        goal.frequencyPeriod = frequencyPeriod
        goal.startDate = startDate
        goal.dueDate = hasDueDate ? dueDate : nil
        goal.status = status

        switch horizon == .longTerm ? .none : parent {
        case .none:
            goal.parentGoal = nil
            goal.parentMilestone = nil
        case .goal(let id):
            goal.parentGoal = goals.first { $0.id == id }
            goal.parentMilestone = nil
        case .milestone(let id):
            goal.parentMilestone = milestones.first { $0.id == id }
            goal.parentGoal = nil
        }
    }
}
