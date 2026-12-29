import SwiftData
import SwiftUI
import TrackerCore

/// Pages pushed from the Tracker tab (one level deep).
enum TrackerPage: Hashable {
    case habits, insights, health
}

/// The Tracker tab: goals and tasks in one list, one add button for every
/// type, and boxes at the bottom that open Habits, Insights and Health.
struct TrackerHomeView: View {
    let open: (TrackerPage) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query(sort: \TaskCategory.order) private var categories: [TaskCategory]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \HealthSample.day, order: .reverse) private var healthSamples: [HealthSample]
    @Query(sort: \Workout.start, order: .reverse) private var workouts: [Workout]

    @State private var taskEditor: TaskEditorTarget?
    @State private var goalEditor: GoalEditorTarget?
    @State private var milestoneEditor: MilestoneEditorTarget?
    @State private var categoryFilter: UUID?
    @State private var showCompleted = true
    @State private var showArchived = false
    @State private var showingReminderSettings = false

    var body: some View {
        GoalGraphReader { graph in
            let dateContext = DateContext.current
            let visibleGoals = goals.filter {
                (showArchived || $0.status != .archived) && (categoryFilter == nil || $0.category?.id == categoryFilter)
            }
            let longTerm = visibleGoals.filter { $0.horizon == .longTerm }
            let standalone = visibleGoals.filter {
                $0.horizon == .shortTerm && $0.parentGoal == nil && $0.parentMilestone == nil
            }
            let visibleTasks = tasks.filter { categoryFilter == nil || $0.category?.id == categoryFilter }
            let itemsByID = Dictionary(visibleTasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let groups = TaskSections.group(visibleTasks.map(\.snapshot), in: dateContext)
                .filter { showCompleted || $0.section != .completed }

            List {
                // Goals
                if !longTerm.isEmpty {
                    Section("Long-term goals") {
                        ForEach(longTerm) { goal in
                            GoalLinkRow(goal: goal, graph: graph, dateContext: dateContext)
                        }
                    }
                }
                if !standalone.isEmpty {
                    Section("Short-term goals") {
                        ForEach(standalone) { goal in
                            GoalLinkRow(goal: goal, graph: graph, dateContext: dateContext)
                        }
                    }
                }
                if longTerm.isEmpty && standalone.isEmpty {
                    Section("Goals") {
                        emptyRow("No goals yet", "Tap + to add a goal. Long-term goals can hold milestones, short-term goals and tasks.")
                    }
                }

                // Tasks
                ForEach(groups, id: \.section) { group in
                    Section {
                        ForEach(group.tasks) { snapshot in
                            if let item = itemsByID[snapshot.id] {
                                taskRow(item, dateContext: dateContext)
                            }
                        }
                        .onDelete { offsets in
                            withAnimation {
                                for index in offsets {
                                    if let item = itemsByID[group.tasks[index].id] { modelContext.delete(item) }
                                }
                            }
                        }
                    } header: {
                        Text("Tasks · \(group.section.title) · \(group.tasks.count)")
                    }
                }
                if groups.isEmpty {
                    Section("Tasks") {
                        if tasks.isEmpty {
                            emptyRow("No tasks yet", "Tap + to add your first task.")
                        } else {
                            emptyRow("Nothing here", "No tasks match this filter.")
                        }
                    }
                }

                // Habits and Insights
                Section {
                    HStack(spacing: 12) {
                        PageBox(title: "Habits", systemImage: "flame", detail: habitsDetail) { open(.habits) }
                            .accessibilityIdentifier("tracker.habits")
                        PageBox(title: "Insights", systemImage: "chart.xyaxis.line", detail: "Charts and trends") {
                            open(.insights)
                        }
                        .accessibilityIdentifier("tracker.insights")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    PageBox(title: "Health", systemImage: "heart.text.square", detail: healthDetail) { open(.health) }
                        .accessibilityIdentifier("tracker.health")
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { filterMenu }
            ToolbarItem(placement: .topBarLeading) {
                Button("Reminder settings", systemImage: "bell.badge") { showingReminderSettings = true }
            }
            ToolbarItem(placement: .primaryAction) { addMenu }
        }
        .sheet(item: $taskEditor) { TaskEditorView(target: $0) }
        .sheet(item: $goalEditor) { GoalEditorView(target: $0) }
        .sheet(item: $milestoneEditor) { MilestoneEditorView(target: $0) }
        .sheet(isPresented: $showingReminderSettings) { ReminderSettingsView() }
    }

    private func taskRow(_ item: TaskItem, dateContext: DateContext) -> some View {
        TaskRow(task: item, dateContext: dateContext) {
            withAnimation(.snappy) { item.toggleCompleted() }
        } onOpen: {
            taskEditor = .existing(item)
        }
        .swipeActions(edge: .leading) {
            let running = TimerActions.runningEntry(for: item) != nil
            Button(running ? "Stop timer" : "Start timer", systemImage: running ? "stop.fill" : "play.fill") {
                withAnimation(.snappy) { TimerActions.toggle(task: item, in: modelContext) }
            }
            .tint(running ? .orange : .accentColor)
        }
    }

    private func emptyRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.body.weight(.medium))
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    /// "2 habits · 1 almost there", from the badge rules.
    private var habitsDetail: String {
        let thresholds = HabitSettings.thresholds
        let statuses = tasks.filter { $0.isRecurring && $0.completedAt == nil }
            .compactMap { $0.habitStatus(thresholds: thresholds) }
        let habits = statuses.filter(\.hasBadge).count
        let almost = statuses.filter { !$0.hasBadge && !$0.isPaused }.count
        if habits == 0 && almost == 0 { return "Streaks and badges" }
        var parts = ["\(habits) habit\(habits == 1 ? "" : "s")"]
        if almost > 0 { parts.append("\(almost) almost") }
        return parts.joined(separator: " · ")
    }

    private var addMenu: some View {
        let longTermGoals = goals.filter { $0.horizon == .longTerm && $0.status != .archived }
        return Menu {
            Button("Task", systemImage: "checklist") { taskEditor = .new(link: .none) }
            Button("Long-term goal", systemImage: "target") { goalEditor = .new(horizon: .longTerm, parent: .none) }
            Button("Short-term goal", systemImage: "scope") { goalEditor = .new(horizon: .shortTerm, parent: .none) }
            Menu {
                ForEach(longTermGoals) { goal in
                    Button(goal.title) { milestoneEditor = .new(goal: goal) }
                }
            } label: {
                Label(longTermGoals.isEmpty ? "Milestone (add a long-term goal first)" : "Milestone in…",
                      systemImage: "flag")
            }
            .disabled(longTermGoals.isEmpty)
        } label: {
            Label("Add", systemImage: "plus")
        }
        .accessibilityIdentifier("tracker.add")
    }

    private var filterMenu: some View {
        Menu {
            Picker("Category", selection: $categoryFilter) {
                Text("All categories").tag(UUID?.none)
                ForEach(categories) { category in
                    Text(category.name).tag(Optional(category.id))
                }
            }
            Toggle("Show completed tasks", isOn: $showCompleted)
            Toggle("Show archived goals", isOn: $showArchived)
        } label: {
            Label("Filter", systemImage: categoryFilter == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
    }
}

/// A rectangle box that opens a page.
extension TrackerHomeView {
    /// "Weight 180.5 lbs · Steps 8,000", or how to start.
    fileprivate var healthDetail: String {
        var latest: [String: HealthSample] = [:]
        for sample in healthSamples where latest[sample.metricRaw] == nil { latest[sample.metricRaw] = sample }
        var shown = [HealthMetric.weight, .steps].compactMap { metric in
            latest[metric.rawValue].map { "\(metric.title) \(metric.format($0.value))" }
        }
        let week = DateContext.trackerCalendar.dateInterval(of: .weekOfYear, for: Date())
        let thisWeek = workouts.filter { week?.contains($0.start) ?? false }.count
        if !workouts.isEmpty { shown.append("\(thisWeek) workout\(thisWeek == 1 ? "" : "s") this week") }
        if !shown.isEmpty { return shown.joined(separator: " · ") }
        return latest.isEmpty ? "Send data from Shortcuts" : "\(latest.count) metrics"
    }
}

private struct PageBox: View {
    let title: String
    let systemImage: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: systemImage).font(.title3).foregroundStyle(.tint)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(.isButton)
    }
}

/// A tab that holds a place for something to come.
struct PlaceholderTabView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        }
    }
}
