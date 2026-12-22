import SwiftUI
import TrackerCore

struct TaskRow: View {
    let task: TaskItem
    let dateContext: DateContext
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(task.isCompleted ? "Mark \(task.title) not done" : "Complete \(task.title)")

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        if let marks = task.priority.marks, !task.isCompleted {
                            Text(marks)
                                .fontWeight(.bold)
                                .foregroundStyle(task.priority == .high ? Color.red : Color.orange)
                                .accessibilityLabel("\(task.priority.title) priority")
                        }
                        Text(task.title)
                            .strikethrough(task.isCompleted)
                            .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    }
                    metaLine
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .tint(.primary)
            .accessibilityLabel(task.title)
            .accessibilityValue(accessibilitySummary)
            .accessibilityHint("Opens the task")
        }
    }

    /// Finished time only; a running timer shows as "Running" instead.
    private var loggedSeconds: TimeInterval {
        TimeTotals.total((task.timeEntries ?? []).filter { $0.end != nil }.map(\.snapshot), now: dateContext.now)
    }

    /// e.g. "High priority, Overdue 1d, Study, 1 of 3 subtasks"
    private var accessibilitySummary: String {
        var parts: [String] = []
        if task.priority != .none && !task.isCompleted { parts.append("\(task.priority.title) priority") }
        if let label = DueLabel(task: task.snapshot, in: dateContext) { parts.append(label.text) }
        if let category = task.category { parts.append(category.name) }
        let subtasks = task.subtasks ?? []
        if !subtasks.isEmpty { parts.append("\(subtasks.filter(\.isDone).count) of \(subtasks.count) subtasks") }
        if TimerActions.runningEntry(for: task) != nil {
            parts.append("Timer running")
        } else if loggedSeconds > 0 {
            parts.append("\(DurationText.short(loggedSeconds)) logged")
        }
        if task.isCompleted { parts.append("Completed") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var metaLine: some View {
        let label = DueLabel(task: task.snapshot, in: dateContext)
        let subtasks = task.subtasks ?? []
        let linkTitle = task.milestone?.title ?? task.goal?.title
        let timerRunning = TimerActions.runningEntry(for: task) != nil
        let logged = loggedSeconds
        if label != nil || task.category != nil || !subtasks.isEmpty || linkTitle != nil || timerRunning || logged > 0 {
            HStack(spacing: 10) {
                if let label {
                    Text(label.text)
                        .foregroundStyle(label.tone.color)
                        .lineLimit(1)
                        .fixedSize()
                }
                if let category = task.category {
                    HStack(spacing: 4) {
                        Circle().fill(category.color).frame(width: 7, height: 7)
                        Text(category.name).lineLimit(1)
                    }
                }
                if let linkTitle {
                    Label(linkTitle, systemImage: "target")
                        .labelStyle(CompactLabelStyle())
                        .lineLimit(1)
                }
                if !subtasks.isEmpty {
                    Label("\(subtasks.filter(\.isDone).count)/\(subtasks.count)", systemImage: "checklist")
                        .labelStyle(CompactLabelStyle())
                }
                if timerRunning {
                    Label("Running", systemImage: "timer")
                        .labelStyle(CompactLabelStyle())
                        .foregroundStyle(.tint)
                } else if logged > 0 {
                    Label(DurationText.short(logged), systemImage: "timer")
                        .labelStyle(CompactLabelStyle())
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

extension Priority {
    var title: String {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    /// Reminders-style marks: ! low, !! medium, !!! high.
    var marks: String? {
        self == .none ? nil : String(repeating: "!", count: rawValue)
    }
}

extension DueLabel.Tone {
    var color: Color {
        switch self {
        case .overdue: .red
        case .dueSoon: .orange
        case .normal: .secondary
        }
    }
}

/// Icon and text with a tight gap, for small metadata.
struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}
