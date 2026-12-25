import SwiftData
import SwiftUI
import TrackerCore

/// The Tasks tab: every task, grouped Overdue / Today / Upcoming / No date /
/// Completed.
struct TasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query(sort: \TaskCategory.order) private var categories: [TaskCategory]

    @State private var editorTarget: TaskEditorTarget?
    @State private var categoryFilter: UUID?
    @State private var showCompleted = true
    @State private var showingReminderSettings = false

    var body: some View {
        let dateContext = DateContext.current
        let visible = tasks.filter { categoryFilter == nil || $0.category?.id == categoryFilter }
        let itemsByID = Dictionary(visible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let groups = TaskSections.group(visible.map(\.snapshot), in: dateContext)
            .filter { showCompleted || $0.section != .completed }

        List {
            ForEach(groups, id: \.section) { group in
                Section {
                    ForEach(group.tasks) { snapshot in
                        if let item = itemsByID[snapshot.id] {
                            TaskRow(task: item, dateContext: dateContext) {
                                withAnimation(.snappy) { item.toggleCompleted() }
                            } onOpen: {
                                editorTarget = .existing(item)
                            }
                            .swipeActions(edge: .leading) {
                                let running = TimerActions.runningEntry(for: item) != nil
                                Button(running ? "Stop timer" : "Start timer",
                                       systemImage: running ? "stop.fill" : "play.fill") {
                                    withAnimation(.snappy) { TimerActions.toggle(task: item, in: modelContext) }
                                }
                                .tint(running ? .orange : .accentColor)
                            }
                        }
                    }
                    .onDelete { offsets in
                        withAnimation {
                            for index in offsets {
                                if let item = itemsByID[group.tasks[index].id] {
                                    modelContext.delete(item)
                                }
                            }
                        }
                    }
                } header: {
                    Text("\(group.section.title) · \(group.tasks.count)")
                }
            }
        }
        .overlay {
            if groups.isEmpty {
                ContentUnavailableView {
                    Label(tasks.isEmpty ? "No tasks yet" : "Nothing here", systemImage: "checklist")
                } description: {
                    Text(tasks.isEmpty ? "Tap + to add your first task." : "No tasks match this filter.")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                filterMenu
            }
            ToolbarItem(placement: .topBarLeading) {
                Button("Reminder settings", systemImage: "bell.badge") { showingReminderSettings = true }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add task", systemImage: "plus") {
                    editorTarget = .new(link: .none)
                }
            }
        }
        .sheet(item: $editorTarget) { target in
            TaskEditorView(target: target)
        }
        .sheet(isPresented: $showingReminderSettings) {
            ReminderSettingsView()
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Category", selection: $categoryFilter) {
                Text("All categories").tag(UUID?.none)
                ForEach(categories) { category in
                    Text(category.name).tag(Optional(category.id))
                }
            }
            Toggle("Show completed", isOn: $showCompleted)
        } label: {
            Label("Filter", systemImage: categoryFilter == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
    }
}

enum TaskEditorTarget: Identifiable {
    case new(link: TaskLinkChoice)
    case existing(TaskItem)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let task): task.id.uuidString
        }
    }
}
