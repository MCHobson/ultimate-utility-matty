import Charts
import SwiftData
import SwiftUI
import TrackerCore

/// The Health page (Tracker → Health): the latest of each metric sent from
/// Shortcuts. Tapping one opens its history in a sheet.
struct HealthView: View {
    @Query(sort: \HealthSample.day, order: .reverse) private var samples: [HealthSample]
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workout.start, order: .reverse) private var workouts: [Workout]
    @State private var shown: HealthMetric?
    @State private var showingWorkouts = false
    @State private var selfTest: String?

    var body: some View {
        let byMetric = Dictionary(grouping: samples, by: \.metricRaw)
        let withData = HealthMetric.allCases.filter { byMetric[$0.rawValue] != nil }
        let without = HealthMetric.allCases.filter { byMetric[$0.rawValue] == nil }
        List {
            if !workouts.isEmpty {
                Section {
                    Button { showingWorkouts = true } label: {
                        WorkoutsRow(workouts: workouts)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("health.workouts")
                }
            }
            if withData.isEmpty && workouts.isEmpty {
                Section {
                    ContentUnavailableView("No Health data yet", systemImage: "heart.text.square",
                                           description: Text("Send it from the Shortcuts app with the “Save Health Data” action."))
                }
            } else if !withData.isEmpty {
                Section {
                    ForEach(withData, id: \.self) { metric in
                        Button { shown = metric } label: {
                            MetricRow(metric: metric, samples: byMetric[metric.rawValue] ?? [])
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("health.\(metric.rawValue)")
                    }
                }
            }
            Section {
                if !without.isEmpty {
                    Text("No data yet: " + (without.map(\.title) + (workouts.isEmpty ? ["Workouts"] : [])).joined(separator: ", "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("In Shortcuts, use Find Health Samples, then Utility's “Save Health Data” with the metric and the samples' values and dates (for Workouts, a table of activity, start time, duration, distance and calories). One value is kept per day, so sending the same days again just updates them. A goal can follow a metric: edit the goal and choose “Track from Health”.")
            }
        }
        .sheet(item: $shown) { metric in
            DetailSheet { HealthMetricView(metric: metric) }
        }
        .sheet(isPresented: $showingWorkouts) {
            DetailSheet { WorkoutsView() }
        }
        .safeAreaInset(edge: .bottom) {
            if let selfTest {
                Text(selfTest).font(.caption).padding(6).accessibilityIdentifier("health.selftest")
            }
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-healthSelfTest") {
                selfTest = HealthSelfTest.run(in: modelContext)
            }
        }
    }
}

/// For UI tests (-healthSelfTest): saves text shaped like Shortcuts' output
/// the way the "Save Health Data" action does, twice, and checks one value
/// per day was kept and updated.
@MainActor
enum HealthSelfTest {
    static func run(in context: ModelContext) -> String {
        do {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "M/d/yy"
            let days = (0..<3).map { formatter.string(from: calendar.date(byAdding: .day, value: $0 - 2, to: today)!) }
            let first = "1000.4\n2000\n3000\n" + days.joined(separator: "\n")
            let second = "2000\n3500.7\n" + days.suffix(2).joined(separator: "\n")
            let metric = HealthMetric.restingEnergy
            _ = try HealthStore.save(HealthDataParser.parse(first), metric: metric, in: context)
            let result = try HealthStore.save(HealthDataParser.parse(second), metric: metric, in: context)
            let raw = metric.rawValue
            let saved = try context.fetch(FetchDescriptor<HealthSample>(predicate: #Predicate { $0.metricRaw == raw },
                                                                        sortBy: [SortDescriptor(\.day)]))
            let values = saved.map(\.value)
            guard values == [1000, 2000, 3501], result.updated == 2, result.added == 0 else {
                return "Health check failed: \(values), \(result.added) added, \(result.updated) updated"
            }
            // Several metrics in one text, each named, joined on one line.
            let iso = DateFormatter()
            iso.locale = Locale(identifier: "en_US_POSIX")
            iso.dateFormat = "yyyy-MM-dd"
            let isoDays = (0..<2).map { iso.string(from: calendar.date(byAdding: .day, value: $0 - 1, to: today)!) }
            let named = "Dietary Energy - 2100 kcal : \(isoDays[0]) Carbohydrates - 180 g : \(isoDays[0]) "
                + "Dietary Energy - 1950 kcal : \(isoDays[1]) Carbohydrates - 165.5 g : \(isoDays[1])"
            var namedDays: [HealthMetric: Int] = [:]
            for (namedMetric, points) in try HealthNames.parse(named) {
                namedDays[namedMetric] = try HealthStore.save(points, metric: namedMetric, in: context).days
            }
            guard namedDays == [.dietaryEnergy: 2, .carbs: 2] else {
                return "Health check failed: named data \(namedDays)"
            }
            if let problem = try workouts(in: context, calendar: calendar, today: today) {
                return "Health check failed: \(problem)"
            }
            return "Health check passed: " + HealthStore.summary(result, metric: metric) + " Workouts OK."
        } catch let error as WorkoutDataError {
            return "Health check failed: \(error.message)"
        } catch let error as HealthDataError {
            return "Health check failed: \(error.message)"
        } catch {
            return "Health check failed: \(error)"
        }
    }

    /// Sends a workout table twice to a "3 times a week, Running" task:
    /// two runs and an "Other" should give two completions, once.
    private static func workouts(in context: ModelContext, calendar: Calendar, today: Date) throws -> String? {
        let task = TaskItem(title: "Workout check")
        context.insert(task)
        task.recurrenceRule = RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3)
        task.recurrenceAnchor = today
        task.dueDate = today
        task.workoutFilter = "Running"
        task.workoutsSince = today
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        let times = [1, 2, 3].map { formatter.string(from: today.addingTimeInterval(Double($0) * 60)) }
        let table = """
        Activity | Start Time | Duration | Distance | Calories
        --- | --- | --- | --- | ---
        Running | \(times[0]) | 30 | 5.01 km | 300 kcal
        Other | \(times[1]) | 20 |  | 150 kcal
        Running | \(times[2]) | 45.5 | 3.1 mi | 420 kcal
        """
        let first = try WorkoutStore.save(WorkoutParser.parse(table), in: context)
        let again = try WorkoutStore.save(WorkoutParser.parse(table), in: context)
        let done = task.completions?.count ?? 0
        let saved = try context.fetch(FetchDescriptor<Workout>()).filter { $0.start >= today && $0.start <= today.addingTimeInterval(240) }
        defer {
            context.delete(task)
            saved.forEach(context.delete)
            try? context.save()
        }
        guard first.added == 3, again.added == 0, again.updated == 3, done == 2, first.tasksCompleted == 2,
              again.tasksCompleted == 0 else {
            return "workouts \(first.added)/\(again.added) added, \(done) completions"
        }
        return nil
    }
}

extension HealthMetric: @retroactive Identifiable {
    public var id: String { rawValue }
}

private struct MetricRow: View {
    let metric: HealthMetric
    let samples: [HealthSample]

    var body: some View {
        let latest = samples.first
        HStack(spacing: 12) {
            Image(systemName: metric.systemImage)
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(metric.title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let latest {
                Text(metric.format(latest.value))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "Today", or "Dec 27" — with a 7-day average for daily totals.
    private var detail: String {
        guard let latest = samples.first else { return "" }
        var text = HealthDayText.text(latest.day)
        if metric.kind != .reading {
            let week = samples.prefix { $0.day > Calendar.current.date(byAdding: .day, value: -7, to: latest.day)! }
            if week.count > 1 {
                let average = week.map(\.value).reduce(0, +) / Double(week.count)
                text += " · 7-day avg \(metric.format(metric.clean(average)))"
            }
        }
        return text
    }
}

enum HealthDayText {
    static func text(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: Date())
        return sameYear ? day.formatted(.dateTime.month(.abbreviated).day())
                        : day.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// One metric's history: a chart of the last 30 values and every day.
struct HealthMetricView: View {
    let metric: HealthMetric
    @Query private var samples: [HealthSample]
    @Environment(\.modelContext) private var modelContext

    init(metric: HealthMetric) {
        self.metric = metric
        let raw = metric.rawValue
        _samples = Query(filter: #Predicate<HealthSample> { $0.metricRaw == raw }, sort: \HealthSample.day, order: .reverse)
    }

    var body: some View {
        List {
            if samples.count > 1 {
                Section {
                    let recent = Array(samples.prefix(30))
                    Chart(recent) { sample in
                        if metric.kind == .reading || metric.kind == .dailyAverage {
                            LineMark(x: .value("Day", sample.day, unit: .day), y: .value(metric.title, sample.value))
                            PointMark(x: .value("Day", sample.day, unit: .day), y: .value(metric.title, sample.value))
                        } else {
                            BarMark(x: .value("Day", sample.day, unit: .day), y: .value(metric.title, sample.value))
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: metric.kind == .dailyTotal))
                    .frame(height: 180)
                    .padding(.vertical, 8)
                }
            }
            Section("\(samples.count) day\(samples.count == 1 ? "" : "s")") {
                ForEach(samples) { sample in
                    HStack {
                        Text(HealthDayText.text(sample.day))
                        Spacer()
                        Text(metric.format(sample.value)).monospacedDigit()
                    }
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(samples[index]) }
                }
            }
        }
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "3 this week · 2 hr 20 min · 18.4 km", last workout on the right.
private struct WorkoutsRow: View {
    let workouts: [Workout]

    var body: some View {
        let calendar = DateContext.trackerCalendar
        let week = calendar.dateInterval(of: .weekOfYear, for: Date())
        let thisWeek = workouts.filter { week?.contains($0.start) ?? false }.map(\.point)
        HStack(spacing: 12) {
            Image(systemName: "figure.run")
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text("Workouts")
                Text("This week: " + (thisWeek.isEmpty ? "none yet" : WorkoutSummary.text(thisWeek)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let last = workouts.first {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(last.type).font(.callout.weight(.semibold))
                    Text(HealthDayText.text(calendar.startOfDay(for: last.start)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every workout, by week.
struct WorkoutsView: View {
    @Query(sort: \Workout.start, order: .reverse) private var workouts: [Workout]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let calendar = DateContext.trackerCalendar
        let weeks = Dictionary(grouping: workouts) { calendar.dateInterval(of: .weekOfYear, for: $0.start)?.start ?? $0.start }
        List {
            ForEach(weeks.keys.sorted(by: >), id: \.self) { week in
                let items = (weeks[week] ?? []).sorted { $0.start > $1.start }
                Section {
                    ForEach(items) { workout in
                        WorkoutLine(workout: workout)
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(items[index]) }
                    }
                } header: {
                    Text("Week of \(week.formatted(.dateTime.month(.abbreviated).day())) · \(WorkoutSummary.text(items.map(\.point)))")
                }
            }
        }
        .navigationTitle("Workouts")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct WorkoutLine: View {
    let workout: Workout

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(workout.type)
                Spacer()
                Text(workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            let figures = [workout.minutes.map { WorkoutSummary.duration($0) },
                           workout.distanceKm.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) km" },
                           workout.calories.map { "\(Int($0.rounded())) cal" }].compactMap { $0 }
            if !figures.isEmpty {
                Text(figures.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout.row")
    }
}
