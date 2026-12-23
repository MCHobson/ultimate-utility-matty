import SwiftData
import SwiftUI
import TrackerCore

/// Habit status, Pause and history for a repeating task. Acts immediately,
/// like the Time section: the completion log isn't part of the task's draft.
struct HabitSection: View {
    let task: TaskItem

    var body: some View {
        let status = task.habitStatus(thresholds: HabitSettings.thresholds)
        Section {
            if let status {
                HabitStatusLine(status: status)
                if !status.history.isEmpty {
                    HabitHistoryStrip(history: status.history)
                }
                Button(status.isPaused ? "Resume" : "Pause", systemImage: status.isPaused ? "play.circle" : "pause.circle") {
                    withAnimation(.snappy) { task.togglePause() }
                }
                .accessibilityIdentifier("habit.pause")
            }
            ForEach(task.sortedCompletions.prefix(5)) { completion in
                CompletionRow(completion: completion)
            }
            .onDelete { offsets in
                let shown = Array(task.sortedCompletions.prefix(5))
                // Undoing the latest returns the task to that occurrence.
                for index in offsets {
                    if index == 0 { task.undo(shown[index]) } else { task.modelContext?.delete(shown[index]) }
                }
            }
        } header: {
            Text(status == nil ? "History" : "Habit")
        } footer: {
            if let status {
                Text(footer(status))
            }
        }
    }

    private func footer(_ status: HabitStatus) -> String {
        if status.isPaused {
            return "Paused: nothing is missed or counted until you resume."
        }
        let t = status.thresholds
        if status.hasGracePass {
            return "Your grace pass forgives the next miss."
        }
        return "Every \(t.gracePassInterval) in a row earns a grace pass that forgives one miss. A miss without one resets the streak."
    }
}

/// "🏅 Habit · 12 in a row · 🛡️" or "Habit in progress 3/5".
struct HabitStatusLine: View {
    let status: HabitStatus

    var body: some View {
        HStack(spacing: 8) {
            if status.hasBadge {
                Label("Habit", systemImage: "medal.fill")
                    .foregroundStyle(.purple)
                    .fontWeight(.semibold)
            } else {
                Label("Habit in progress \(status.towardBadge)/\(status.thresholds.badgeStreak)", systemImage: "medal")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(status.streak) in a row")
                .monospacedDigit()
            if status.hasGracePass {
                Image(systemName: "shield.fill")
                    .foregroundStyle(.teal)
                    .accessibilityLabel("Grace pass")
            }
            if status.isPaused {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Paused")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("habit.status")
    }
}

/// The last occurrences as dots: done, missed (forgiven), paused, open.
struct HabitHistoryStrip: View {
    let history: [OccurrenceRecord]
    var count = 14

    var body: some View {
        let recent = Array(history.suffix(count))
        HStack(spacing: 5) {
            ForEach(Array(recent.enumerated()), id: \.offset) { _, record in
                dot(record)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(recent))
    }

    @ViewBuilder
    private func dot(_ record: OccurrenceRecord) -> some View {
        switch record.outcome {
        case .done:
            Circle().fill(Color.purple).frame(width: 12, height: 12)
        case .missed:
            Circle().strokeBorder(record.forgiven ? Color.teal : Color.red, lineWidth: 2).frame(width: 12, height: 12)
        case .paused:
            Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 12, height: 4)
        case .pending:
            Circle().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])).frame(width: 12, height: 12)
        }
    }

    private func summary(_ records: [OccurrenceRecord]) -> String {
        let done = records.filter { $0.outcome == .done }.count
        let missed = records.filter { $0.outcome == .missed }.count
        return "Last \(records.count): \(done) done, \(missed) missed"
    }
}

/// "Dec 18    ✓ 8:00 PM", or "✓ Dec 19, 8:00 PM" when done on a later day.
struct CompletionRow: View {
    let completion: TaskCompletion

    var body: some View {
        let sameDay = Calendar.current.isDate(completion.completedAt, inSameDayAs: completion.occurrenceDate)
        HStack {
            Text(completion.occurrenceDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            Spacer()
            Label(sameDay
                  ? completion.completedAt.formatted(date: .omitted, time: .shortened)
                  : completion.completedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()),
                  systemImage: "checkmark")
                .labelStyle(CompactLabelStyle())
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
