import Foundation
import SwiftData
import TrackerCore

/// Saves Health data sent from Shortcuts: one value per metric per day, so
/// sending the same days again updates them instead of adding copies.
@MainActor
enum HealthStore {
    struct SaveResult {
        var added = 0
        var updated = 0
        var latest: HealthSeries.Day?
        var days: Int { added + updated }
    }

    @discardableResult
    static func save(_ points: [HealthPoint], metric: HealthMetric, in context: ModelContext,
                     calendar: Calendar = .current, now: Date = Date(), isSample: Bool = false,
                     keepingIDs ids: [UUID] = []) throws -> SaveResult {
        let days = HealthSeries.byDay(points, metric: metric, calendar: calendar)
        // From an import: new samples keep the file's ids (matched by day).
        var idByDay: [Date: UUID] = [:]
        for (point, id) in zip(points, ids) { idByDay[calendar.startOfDay(for: point.date)] = id }
        let raw = metric.rawValue
        let existing = try context.fetch(FetchDescriptor<HealthSample>(predicate: #Predicate { $0.metricRaw == raw }))
        var byDay: [Date: HealthSample] = [:]
        for sample in existing {
            // Older duplicates for one day (shouldn't happen) are removed.
            if let kept = byDay[sample.day] { context.delete(kept.updatedAt < sample.updatedAt ? kept : sample) }
            byDay[sample.day] = byDay[sample.day].map { $0.updatedAt < sample.updatedAt ? sample : $0 } ?? sample
        }
        var result = SaveResult()
        for day in days {
            if let sample = byDay[day.day] {
                // A reading sent again from earlier in the day doesn't replace a later one.
                if metric.kind == .reading, sample.date > day.date, sample.day == calendar.startOfDay(for: sample.date) {
                    continue
                }
                if sample.value != day.value || sample.date != day.date {
                    sample.value = day.value
                    sample.date = day.date
                    sample.updatedAt = now
                }
                result.updated += 1
            } else {
                let sample = HealthSample(metric: raw, day: day.day, date: day.date, value: day.value)
                if let id = idByDay[day.day] { sample.id = id }
                sample.isSample = isSample
                sample.updatedAt = now
                context.insert(sample)
                byDay[day.day] = sample
                result.added += 1
            }
        }
        result.latest = days.last
        try context.save()
        return result
    }

    /// "Saved 8 days of Steps (5 new). Latest: 7,500 steps on Dec 28."
    static func summary(_ result: SaveResult, metric: HealthMetric) -> String {
        var text = "Saved \(result.days) day\(result.days == 1 ? "" : "s") of \(metric.title)"
        if result.updated > 0 { text += " (\(result.added) new)" }
        text += "."
        if let latest = result.latest {
            text += " Latest: \(metric.format(latest.value)) on \(latest.day.formatted(.dateTime.month(.abbreviated).day()))."
        }
        return text
    }
}
