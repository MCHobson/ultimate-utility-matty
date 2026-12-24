import SwiftData
import SwiftUI
import TrackerCore

/// The Habits tab: repeating tasks that earned the badge, and those on the way
/// (PLAN.md §3.1). Habits are never created here: a task earns them.
struct HabitsView: View {
    @Query(filter: #Predicate<TaskItem> { $0.recurrenceFrequencyRaw != nil && $0.completedAt == nil },
           sort: \TaskItem.createdAt)
    private var repeating: [TaskItem]
    @AppStorage(HabitSettings.badgeKey) private var badgeStreak = HabitThresholds.default.badgeStreak
    @AppStorage(HabitSettings.passKey) private var passInterval = HabitThresholds.default.gracePassInterval
    @State private var editorTarget: TaskEditorTarget?
    @State private var showingSettings = false

    var body: some View {
        let thresholds = HabitThresholds(badgeStreak: badgeStreak, gracePassInterval: passInterval, maxGracePasses: 1)
        let now = Date()
        let rows = repeating.compactMap { task in
            task.habitStatus(thresholds: thresholds, now: now).map { HabitListItem(task: task, status: $0) }
        }
        let habits = rows.filter { $0.status.hasBadge && !$0.status.isPaused }
            .sorted { $0.status.streak > $1.status.streak }
        let almost = rows.filter { !$0.status.hasBadge && !$0.status.isPaused }
            .sorted { $0.status.streak > $1.status.streak }
        let paused = rows.filter { $0.status.isPaused }

        List {
            if !habits.isEmpty {
                Section("Habits · \(habits.count)") {
                    ForEach(habits) { row in habitRow(row.task, row.status) }
                }
            }
            if !almost.isEmpty {
                Section {
                    ForEach(almost) { row in habitRow(row.task, row.status) }
                } header: {
                    Text("Almost there · \(almost.count)")
                } footer: {
                    Text("\(thresholds.badgeStreak) in a row earns the badge.")
                }
            }
            if !paused.isEmpty {
                Section("Paused · \(paused.count)") {
                    ForEach(paused) { row in habitRow(row.task, row.status) }
                }
            }
            if !rows.isEmpty {
                Section {
                    EmptyView()
                } footer: {
                    Text("A habit keeps its badge while you keep it up. Every \(thresholds.gracePassInterval) in a row earns a grace pass (one at a time) that forgives a miss. A miss without one takes the badge away; your best streak is kept.")
                }
            }
        }
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView {
                    Label("No habits yet", systemImage: "medal")
                } description: {
                    Text("Make a task repeat on a schedule, then complete it \(thresholds.badgeStreak) times in a row to earn a Habit badge.")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Habit settings", systemImage: "slider.horizontal.3") { showingSettings = true }
            }
        }
        .sheet(item: $editorTarget) { target in
            TaskEditorView(target: target)
        }
        .sheet(isPresented: $showingSettings) {
            HabitSettingsView(badgeStreak: $badgeStreak, passInterval: $passInterval)
        }
    }

    private func habitRow(_ task: TaskItem, _ status: HabitStatus) -> some View {
        HabitRow(task: task, status: status) {
            editorTarget = .existing(task)
        }
        .swipeActions(edge: .trailing) {
            Button(status.isPaused ? "Resume" : "Pause", systemImage: status.isPaused ? "play.fill" : "pause.fill") {
                withAnimation(.snappy) { task.togglePause() }
            }
            .tint(.orange)
        }
        .swipeActions(edge: .leading) {
            let doneToday = task.completionToday() != nil
            Button(doneToday ? "Undo" : "Complete", systemImage: doneToday ? "arrow.uturn.backward" : "checkmark") {
                withAnimation(.snappy) { task.toggleCompleted() }
            }
            .tint(.green)
        }
    }
}

struct HabitListItem: Identifiable {
    let task: TaskItem
    let status: HabitStatus
    var id: UUID { task.id }
}

struct HabitRow: View {
    let task: TaskItem
    let status: HabitStatus
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(task.title).font(.body.weight(.medium))
                    Spacer()
                    if task.completionToday() != nil {
                        Label("Done today", systemImage: "checkmark.circle.fill")
                            .labelStyle(CompactLabelStyle())
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                HabitStatusLine(status: status)
                    .font(.subheadline)
                HabitHistoryStrip(history: status.history)
                HStack(spacing: 10) {
                    if let rule = task.recurrenceRule {
                        Text(rule.summary(calendar: DateContext.trackerCalendar, anchor: task.recurrenceAnchor))
                    }
                    if let progress = task.periodProgress() {
                        Text(progress.text)
                    }
                    if status.bestStreak > status.streak {
                        Text("Best \(status.bestStreak)")
                    }
                    if !status.hasBadge && !status.hasGracePass && status.streak > 0 {
                        Text("\(status.towardPass)/\(status.thresholds.gracePassInterval) to a pass")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .tint(.primary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("habit.row")
    }
}

struct HabitSettingsView: View {
    @Binding var badgeStreak: Int
    @Binding var passInterval: Int
    @AppStorage(DateContext.firstWeekdayKey) private var firstWeekday = 2
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $badgeStreak, in: 2...30) {
                        LabeledContent("Badge after", value: "\(badgeStreak) in a row")
                    }
                    Stepper(value: $passInterval, in: 2...60) {
                        LabeledContent("Grace pass every", value: "\(passInterval) in a row")
                    }
                } footer: {
                    Text("Changes apply to every habit straight away, because badges are worked out from your history.")
                }
                Section {
                    Picker("Week starts on", selection: $firstWeekday) {
                        ForEach(1...7, id: \.self) { day in
                            Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                        }
                    }
                    .onChange(of: firstWeekday) { RecurrenceSync.catchUp(in: modelContext) }
                } footer: {
                    Text("Used for \"times a week\" tasks and this week's totals.")
                }
                Section {
                    Button("Reset to 5 and 8") {
                        badgeStreak = HabitThresholds.default.badgeStreak
                        passInterval = HabitThresholds.default.gracePassInterval
                    }
                }
            }
            .navigationTitle("Habit settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
