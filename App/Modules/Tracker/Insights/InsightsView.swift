import Charts
import SwiftData
import SwiftUI
import TrackerCore

/// Performance analytics (PLAN.md Phase 5), in plain styling for now: the
/// last 7 or 30 days against the same stretch just before.
struct InsightsView: View {
    @Query private var tasks: [TaskItem]
    @Query private var timeEntries: [TimeEntry]
    @Query private var goals: [Goal]
    @AppStorage("insights.range") private var rangeRaw = InsightsRange.week.rawValue

    private var range: InsightsRange { InsightsRange(rawValue: rangeRaw) ?? .week }

    var body: some View {
        if tasks.isEmpty && timeEntries.isEmpty && goals.isEmpty {
            ContentUnavailableView("Nothing to show yet", systemImage: "chart.xyaxis.line",
                                   description: Text("Complete tasks and log time to see how you're doing."))
        } else {
            GoalGraphReader { graph in
                content(graph: graph)
            }
        }
    }

    private func content(graph: GoalGraph) -> some View {
        let context = DateContext.current
        let report = InsightsEngine.report(tasks: tasks.map(\.snapshot), timeEntries: timeEntries.map(\.snapshot),
                                           range: range, context: context)
        return List {
            Section {
                Picker("Range", selection: $rangeRaw) {
                    ForEach(InsightsRange.allCases, id: \.self) { range in
                        Text("Last \(range.title)").tag(range.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("insights.range")
            }

            Section {
                MetricRow(title: "Completed", value: "\(report.completed.current)",
                          delta: InsightsText.delta(report.completed.current, report.completed.previous),
                          trend: report.completed.current - report.completed.previous)
                MetricRow(title: "On time", value: InsightsText.percent(report.onTime.current),
                          delta: InsightsText.delta(report.onTime.current, report.onTime.previous),
                          trend: trend(report.onTime))
                MetricRow(title: "Focus time", value: DurationText.short(report.focusSeconds.current),
                          delta: InsightsText.delta(seconds: report.focusSeconds.current, report.focusSeconds.previous),
                          trend: Int(report.focusSeconds.current - report.focusSeconds.previous) / 60)
                MetricRow(title: "Habit consistency", value: InsightsText.percent(report.habitConsistency.current),
                          delta: InsightsText.delta(report.habitConsistency.current, report.habitConsistency.previous),
                          trend: trend(report.habitConsistency))
                MetricRow(title: "Overdue now", value: "\(report.overdueNow)", delta: nil, trend: 0)
            } header: {
                Text("Last \(range.title)")
            } footer: {
                Text("Changes compare with the \(range.title) before. On time counts tasks done by their due day. Habit consistency is the share of repeating-task occurrences done before the next was due.")
            }

            Section("Completed per day") {
                DayChart(days: report.days, range: range, value: { Double($0.completed) }, unit: "tasks")
            }

            Section("Focus time per day") {
                DayChart(days: report.days, range: range, value: { $0.focusSeconds / 3600 }, unit: "hours")
            }

            if !report.topTime.isEmpty {
                Section("Where the time went") {
                    ForEach(report.topTime, id: \.target) { share in
                        LabeledContent(title(of: share.target), value: DurationText.short(share.seconds))
                            .monospacedDigit()
                    }
                }
            }

            goalsSection(graph: graph, context: context)
            habitsSection
        }
        .accessibilityIdentifier("insights.list")
    }

    private func trend(_ metric: InsightsMetric<Double?>) -> Int {
        guard let current = metric.current, let previous = metric.previous else { return 0 }
        return Int(((current - previous) * 100).rounded())
    }

    private func title(of target: TimeTarget) -> String {
        switch target {
        case .task(let id): tasks.first { $0.id == id }?.title ?? "Deleted task"
        case .goal(let id): goals.first { $0.id == id }?.title ?? "Deleted goal"
        }
    }

    // MARK: Goals

    @ViewBuilder
    private func goalsSection(graph: GoalGraph, context: DateContext) -> some View {
        let tracked = goals.filter { $0.status == .active && $0.dueDate != nil }.compactMap { goal -> TrackedGoal? in
            let progress = ProgressEngine.progress(of: goal.id, in: graph, context: context)
            guard !progress.isComplete else { return nil }
            return TrackedGoal(goal: goal, progress: progress,
                               pace: ProgressEngine.pace(of: goal.snapshot, progress: progress, context: context))
        }
        if !tracked.isEmpty {
            Section {
                HStack {
                    ForEach([GoalPace.ahead, .onTrack, .behind], id: \.self) { pace in
                        VStack(spacing: 2) {
                            Text("\(tracked.filter { $0.pace == pace }.count)")
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                            Text("\(pace.symbol) \(pace.title)")
                                .font(.caption)
                                .foregroundStyle(pace.color)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                ForEach(tracked.filter { $0.pace == .behind }) { item in
                    LabeledContent(item.goal.title, value: GoalSummaryText.percent(item.progress))
                        .monospacedDigit()
                }
            } header: {
                Text("Goal pace")
            } footer: {
                Text("Active goals with a due date. Behind goals are listed.")
            }
        }
    }

    // MARK: Habits

    @ViewBuilder
    private var habitsSection: some View {
        let thresholds = HabitSettings.thresholds
        let statuses = tasks.compactMap { task in task.habitStatus(thresholds: thresholds).map { HabitListItem(task: task, status: $0) } }
        if !statuses.isEmpty {
            Section("Habits") {
                LabeledContent("Badges held", value: "\(statuses.filter { $0.status.hasBadge }.count) of \(statuses.count)")
                LabeledContent("Grace passes held", value: "\(statuses.filter { $0.status.hasGracePass }.count)")
                if let best = statuses.max(by: { $0.status.streak < $1.status.streak }), best.status.streak > 0 {
                    LabeledContent("Longest streak now", value: "\(best.task.title) · \(best.status.streak)")
                }
            }
            .monospacedDigit()
        }
    }
}

private struct TrackedGoal: Identifiable {
    let goal: Goal
    let progress: GoalProgress
    let pace: GoalPace
    var id: UUID { goal.id }
}

/// A metric with its change: "12   +3".
private struct MetricRow: View {
    let title: String
    let value: String
    let delta: String?
    /// Positive is better; 0 or a missing comparison shows neutral.
    let trend: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer()
            Text(value)
                .font(.body.weight(.semibold))
                .monospacedDigit()
            if let delta {
                Text(delta)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(trend > 0 ? Color.green : trend < 0 ? Color.red : Color.secondary)
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("metric.\(title)")
    }
}

private struct DayChart: View {
    let days: [DayStat]
    let range: InsightsRange
    let value: (DayStat) -> Double
    let unit: String

    var body: some View {
        Chart(days) { day in
            BarMark(x: .value("Day", day.day, unit: .day), y: .value(unit.capitalized, value(day)))
                .foregroundStyle(Color.accentColor)
        }
        .chartXAxis {
            if range == .week {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                }
            } else {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day(), collisionResolution: .greedy)
                }
            }
        }
        .frame(height: 140)
        .padding(.vertical, 6)
        .accessibilityLabel("\(unit.capitalized) per day")
    }
}
