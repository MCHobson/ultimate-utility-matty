import SwiftData
import SwiftUI
import TrackerCore

/// Create or edit a task. Changes are kept in a draft and only written when
/// Save is tapped, so Cancel leaves the task untouched.
struct TaskEditorView: View {
    let target: TaskEditorTarget

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TaskCategory.order) private var categories: [TaskCategory]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var milestones: [Milestone]
    @Query(sort: \Workout.start, order: .reverse) private var workouts: [Workout]

    @State private var draft: TaskDraft
    @State private var confirmingDelete = false
    @State private var timeEditor: TimeEntryEditorTarget?
    @FocusState private var focusedSubtask: UUID?

    init(target: TaskEditorTarget) {
        self.target = target
        switch target {
        case .new(let link):
            var draft = TaskDraft()
            draft.link = link
            _draft = State(initialValue: draft)
        case .existing(let task): _draft = State(initialValue: TaskDraft(task: task))
        }
    }

    private var isNew: Bool {
        if case .new = target { return true }
        return false
    }

    /// Active goals, plus whatever the task is linked to now.
    private var linkableGoals: [Goal] {
        goals.filter { goal in
            goal.status == .active || goal.status == .paused
                || draft.link == .goal(goal.id)
                || goal.sortedMilestones.contains { draft.link == .milestone($0.id) }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title)
                        .accessibilityIdentifier("task.title")
                    TextField("Notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...6)
                }

                Section("Priority") {
                    Picker("Priority", selection: $draft.priority) {
                        ForEach(Priority.allCases, id: \.self) { priority in
                            Text(priority.title).tag(priority)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("Due date", isOn: $draft.hasDueDate.animation())
                    if draft.hasDueDate {
                        if draft.repeatFrequency == nil {
                            Picker("Due on", selection: $draft.dueIsWeek.animation()) {
                                Text("A day").tag(false)
                                Text("Sometime that week").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("task.dueKind")
                        }
                        if draft.dueIsWeek && draft.repeatFrequency == nil {
                            DatePicker("Week of", selection: $draft.dueDate, displayedComponents: .date)
                        } else {
                            DatePicker("Date", selection: $draft.dueDate, displayedComponents: .date)
                            Toggle("Time", isOn: $draft.hasDueTime.animation())
                            if draft.hasDueTime {
                                DatePicker("Time", selection: $draft.dueDate, displayedComponents: .hourAndMinute)
                            }
                        }
                        ReminderPicker(minutes: $draft.reminderOffsetMinutes,
                                       hasDueTime: draft.hasDueTime && !draft.isWeekDue)
                    }
                } header: {
                    Text("Due")
                } footer: {
                    if draft.hasDueDate && draft.isWeekDue {
                        Text(draft.weekFooter)
                    }
                }

                if !draft.isWeekDue {
                    RepeatEditorSection(draft: $draft)
                }

                Section {
                    let types = Array(Set(workouts.map(\.type) + [draft.workoutFilter ?? ""].filter { !$0.isEmpty })).sorted()
                    Picker("Complete from workouts", selection: $draft.workoutFilter) {
                        Text("Off").tag(String?.none)
                        Text("Any workout").tag(String?.some(""))
                        ForEach(types, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .accessibilityIdentifier("task.workouts")
                } footer: {
                    if draft.workoutFilter != nil {
                        Text(draft.repeatRule?.mode == .timesPerPeriod
                             ? "Each workout from Health counts as one time. A time you tick yourself on a day stands in for that day's first workout."
                             : draft.repeatRule != nil
                             ? "A workout from Health on or after the due day checks off that day's occurrence."
                             : "The first workout from Health checks it off.")
                    }
                }

                Section("Category") {
                    Picker("Category", selection: $draft.categoryID) {
                        Text("None").tag(UUID?.none)
                        ForEach(categories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                    NavigationLink("Manage categories") {
                        CategoriesView()
                    }
                }

                Section {
                    Picker("Counts toward", selection: $draft.link) {
                        Text("Nothing").tag(TaskLinkChoice.none)
                        ForEach(linkableGoals) { goal in
                            Text(goal.title).tag(TaskLinkChoice.goal(goal.id))
                            ForEach(goal.sortedMilestones) { milestone in
                                Text("\(goal.title) › \(milestone.title)").tag(TaskLinkChoice.milestone(milestone.id))
                            }
                        }
                    }
                } header: {
                    Text("Goal")
                } footer: {
                    Text("Completing the task updates the goal's progress.")
                }

                Section("Subtasks") {
                    ForEach($draft.subtasks) { $subtask in
                        HStack(spacing: 10) {
                            Button {
                                subtask.isDone.toggle()
                            } label: {
                                Image(systemName: subtask.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(subtask.isDone ? Color.green : Color.secondary)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(subtask.isDone ? "Mark subtask not done" : "Complete subtask")
                            TextField("Subtask", text: $subtask.title)
                                .focused($focusedSubtask, equals: subtask.id)
                                .strikethrough(subtask.isDone)
                        }
                    }
                    .onDelete { draft.subtasks.remove(atOffsets: $0) }
                    .onMove { draft.subtasks.move(fromOffsets: $0, toOffset: $1) }

                    Button("Add subtask", systemImage: "plus") {
                        let subtask = SubtaskDraft()
                        draft.subtasks.append(subtask)
                        focusedSubtask = subtask.id
                    }
                }

                if case .existing(let task) = target, task.isRecurring || !(task.completions ?? []).isEmpty {
                    HabitSection(task: task)
                }

                if case .existing(let task) = target {
                    TimeSection(owner: .task(task)) { timeEditor = $0 }
                }

                if !isNew {
                    Section {
                        Button("Delete task", role: .destructive) {
                            confirmingDelete = true
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "New task" : "Edit task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(draft.trimmedTitle.isEmpty)
                }
            }
            .sheet(item: $timeEditor) { target in
                TimeEntryEditorView(target: target)
            }
            .confirmationDialog("Delete this task?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete task", role: .destructive) { deleteTask() }
            }
        }
    }

    private func save() {
        let task: TaskItem
        switch target {
        case .new:
            task = TaskItem(title: draft.trimmedTitle)
            modelContext.insert(task)
        case .existing(let existing):
            task = existing
        }
        let wasFollowing = task.workoutFilter != nil
        draft.apply(to: task, categories: categories, goals: goals, milestones: milestones, context: modelContext)
        task.workoutFilter = draft.workoutFilter
        if task.workoutFilter != nil && !wasFollowing {
            // Workouts from the start of this week count.
            let calendar = DateContext.trackerCalendar
            task.workoutsSince = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        }
        try? modelContext.save()
        WorkoutStore.sync(in: modelContext)
        NotificationService.shared.refresh()
        dismiss()
    }

    private func deleteTask() {
        if case .existing(let task) = target {
            modelContext.delete(task)
        }
        dismiss()
    }
}

enum TaskLinkChoice: Hashable {
    case none
    case goal(UUID)
    case milestone(UUID)
}

struct SubtaskDraft: Identifiable {
    var id = UUID()
    var title = ""
    var isDone = false
}

struct TaskDraft {
    var title = ""
    var notes = ""
    var priority: Priority = .none
    var hasDueDate = false
    var dueDate = Calendar.current.startOfDay(for: Date())
    var hasDueTime = false
    /// Due sometime in the week containing `dueDate` (one-off tasks only).
    var dueIsWeek = false
    var reminderOffsetMinutes: Int?
    /// nil = off, "" = any workout, else a type.
    var workoutFilter: String?
    var categoryID: UUID?
    var link: TaskLinkChoice = .none
    var subtasks: [SubtaskDraft] = []
    var repeatFrequency: RecurrenceRule.Frequency?
    var repeatInterval = 1
    var repeatWeekdays: Set<Int> = []
    var repeatDayOfMonth: Int?
    var repeatMode: RecurrenceRule.Mode = .fixed
    var repeatTimes = 3
    var repeatHasEnd = false
    var repeatEnd = Calendar.current.date(byAdding: .month, value: 3, to: Calendar.current.startOfDay(for: Date())) ?? Date()

    var repeatRule: RecurrenceRule? {
        guard let repeatFrequency else { return nil }
        return RecurrenceRule(
            frequency: repeatFrequency,
            interval: repeatInterval,
            weekdays: repeatFrequency == .weekly ? repeatWeekdays : [],
            dayOfMonth: repeatFrequency == .monthly ? repeatDayOfMonth : nil,
            mode: repeatMode,
            timesPerPeriod: repeatTimes,
            endDate: repeatHasEnd ? repeatEnd : nil
        )
    }

    var isWeekDue: Bool { dueIsWeek && repeatFrequency == nil }

    /// "Due by Sunday, Jan 3. Shows under This week all week."
    var weekFooter: String {
        let calendar = DateContext.trackerCalendar
        let first = WeekDue.firstDay(forLastDay: WeekDue.lastDay(ofWeekContaining: dueDate, calendar: calendar),
                                     calendar: calendar)
        let last = WeekDue.lastDay(ofWeekContaining: dueDate, calendar: calendar)
        let style = Date.FormatStyle().month(.abbreviated).day()
        return "\(first.formatted(style)) – \(last.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())). It stays under This week until then, and is overdue after."
    }

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    init() {}

    init(task: TaskItem) {
        title = task.title
        notes = task.notes
        priority = task.priority
        hasDueDate = task.dueDate != nil
        dueDate = task.dueDate ?? Calendar.current.startOfDay(for: Date())
        hasDueTime = task.hasDueTime
        dueIsWeek = task.dueIsWeek
        reminderOffsetMinutes = task.reminderOffsetMinutes
        workoutFilter = task.workoutFilter
        categoryID = task.category?.id
        if let milestone = task.milestone {
            link = .milestone(milestone.id)
        } else if let goal = task.goal {
            link = .goal(goal.id)
        }
        subtasks = task.sortedSubtasks.map { SubtaskDraft(title: $0.title, isDone: $0.isDone) }
        if let rule = task.recurrenceRule {
            repeatFrequency = rule.frequency
            repeatInterval = rule.interval
            repeatWeekdays = rule.weekdays
            repeatDayOfMonth = rule.dayOfMonth
            repeatMode = rule.mode
            repeatTimes = rule.mode == .timesPerPeriod ? rule.timesPerPeriod : 3
            repeatHasEnd = rule.endDate != nil
            repeatEnd = rule.endDate ?? repeatEnd
        }
    }

    func apply(
        to task: TaskItem,
        categories: [TaskCategory],
        goals: [Goal],
        milestones: [Milestone],
        context: ModelContext
    ) {
        task.title = trimmedTitle
        task.notes = notes
        task.priority = priority
        if hasDueDate && isWeekDue {
            task.dueDate = WeekDue.lastDay(ofWeekContaining: dueDate, calendar: DateContext.trackerCalendar)
            task.hasDueTime = false
            task.dueIsWeek = true
            task.reminderOffsetMinutes = reminderOffsetMinutes.map { $0 >= 1_440 ? 1_440 : 0 }
        } else if hasDueDate {
            task.dueIsWeek = false
            task.dueDate = hasDueTime ? dueDate : Calendar.current.startOfDay(for: dueDate)
            task.hasDueTime = hasDueTime
            let choices = hasDueTime ? ReminderChoice.timed : ReminderChoice.allDay
            task.reminderOffsetMinutes = reminderOffsetMinutes.map { minutes in
                choices.contains(minutes) ? minutes : (minutes >= 1_440 ? 1_440 : 0)
            }
        } else {
            task.dueDate = nil
            task.hasDueTime = false
            task.dueIsWeek = false
            task.reminderOffsetMinutes = nil
        }
        task.category = categories.first { $0.id == categoryID }

        // Repeat: a new or changed schedule counts from the chosen due date, and
        // so does one with no completions yet. Once there's a history, the
        // schedule keeps its start so the streak stays intact.
        let rule = hasDueDate ? repeatRule : nil
        if rule != task.recurrenceRule || (rule != nil && task.sortedCompletions.isEmpty) {
            task.recurrenceRule = rule
            task.recurrenceAnchor = rule == nil ? nil : task.dueDate
        }
        if rule != nil { task.completedAt = nil }

        switch link {
        case .none:
            task.goal = nil
            task.milestone = nil
        case .goal(let id):
            task.goal = goals.first { $0.id == id }
            task.milestone = nil
        case .milestone(let id):
            task.milestone = milestones.first { $0.id == id }
            task.goal = nil
        }

        for old in task.subtasks ?? [] {
            context.delete(old)
        }
        task.subtasks = subtasks
            .filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
            .enumerated()
            .map { index, draft in Subtask(title: draft.title, isDone: draft.isDone, order: index) }
    }
}
