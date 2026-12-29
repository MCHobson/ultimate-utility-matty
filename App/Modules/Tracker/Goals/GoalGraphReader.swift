import SwiftData
import SwiftUI
import TrackerCore

/// Reads every goal-related record and hands the content an up-to-date
/// `GoalGraph`, so progress always reflects the latest changes.
struct GoalGraphReader<Content: View>: View {
    @Query private var goals: [Goal]
    @Query private var milestones: [Milestone]
    @Query private var tasks: [TaskItem]
    @Query private var entries: [ProgressEntry]
    @Query private var timeEntries: [TimeEntry]
    @Query private var health: [HealthSample]
    @Query private var workouts: [Workout]

    @ViewBuilder let content: (GoalGraph) -> Content

    var body: some View {
        content(GoalGraphBuilder(goals: goals, milestones: milestones, tasks: tasks,
                                 entries: entries, timeEntries: timeEntries, health: health,
                                 workouts: workouts).build())
    }
}

extension GoalPace {
    var color: Color {
        switch self {
        case .ahead: .green
        case .onTrack: .blue
        case .behind: .red
        }
    }
}

/// Progress bar, percentage, summary and pace for one goal.
struct GoalProgressSummary: View {
    let goal: Goal
    let progress: GoalProgress
    let pace: GoalPace
    var showsPace = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: progress.fraction)
                .tint(progress.isComplete ? .green : pace.color)
            HStack(spacing: 6) {
                Text(GoalSummaryText.percent(progress))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                Text(GoalSummaryText.summary(measurement: goal.measurement, progress: progress,
                                             unit: goal.unit, frequencyPeriod: goal.frequencyPeriod))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if progress.isComplete {
                    Label("Done", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .labelStyle(.titleAndIcon)
                } else if showsPace && goal.dueDate != nil {
                    Text("\(pace.symbol) \(pace.title)")
                        .foregroundStyle(pace.color)
                        .fontWeight(.semibold)
                }
            }
            .font(.caption)
        }
    }
}
