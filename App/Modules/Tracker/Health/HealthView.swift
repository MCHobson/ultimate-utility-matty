import Charts
import SwiftData
import SwiftUI
import TrackerCore

/// The Health page (Tracker → Health): the latest of each metric sent from
/// Shortcuts. Tapping one opens its history in a sheet.
struct HealthView: View {
    @Query(sort: \HealthSample.day, order: .reverse) private var samples: [HealthSample]
    @Environment(\.modelContext) private var modelContext
    @State private var shown: HealthMetric?
    @State private var selfTest: String?

    var body: some View {
        let byMetric = Dictionary(grouping: samples, by: \.metricRaw)
        let withData = HealthMetric.allCases.filter { byMetric[$0.rawValue] != nil }
        let without = HealthMetric.allCases.filter { byMetric[$0.rawValue] == nil }
        List {
            if withData.isEmpty {
                Section {
                    ContentUnavailableView("No Health data yet", systemImage: "heart.text.square",
                                           description: Text("Send it from the Shortcuts app with the “Save Health Data” action."))
                }
            } else {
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
                    Text("No data yet: " + without.map(\.title).joined(separator: ", "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("In Shortcuts, use Find Health Samples, then Utility's “Save Health Data” with the metric and the samples' values and dates. One value is kept per day, so sending the same days again just updates them. A goal can follow a metric: edit the goal and choose “Track from Health”.")
            }
        }
        .sheet(item: $shown) { metric in
            DetailSheet { HealthMetricView(metric: metric) }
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
            return "Health check passed: " + HealthStore.summary(result, metric: metric)
        } catch let error as HealthDataError {
            return "Health check failed: \(error.message)"
        } catch {
            return "Health check failed: \(error)"
        }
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
