import Foundation
import SwiftData
import TrackerCore

extension Workout {
    var point: WorkoutPoint {
        WorkoutPoint(type: type, start: start, minutes: minutes, distanceKm: distanceKm, calories: calories)
    }
}

/// Saves workouts sent from Shortcuts and checks off tasks that follow them.
@MainActor
enum WorkoutStore {
    struct SaveResult {
        var added = 0
        var updated = 0
        var tasksCompleted = 0
    }

    @discardableResult
    static func save(_ points: [WorkoutPoint], in context: ModelContext, isSample: Bool = false,
                     ids: [UUID] = []) throws -> SaveResult {
        let existing = try context.fetch(FetchDescriptor<Workout>())
        var byKey = Dictionary(existing.map { ($0.point.key, $0) }, uniquingKeysWith: { first, _ in first })
        var result = SaveResult()
        for (index, point) in points.enumerated() {
            if let workout = byKey[point.key] {
                // Keep figures already known if this send leaves them out.
                workout.minutes = point.minutes ?? workout.minutes
                workout.distanceKm = point.distanceKm ?? workout.distanceKm
                workout.calories = point.calories ?? workout.calories
                result.updated += 1
            } else {
                let workout = Workout(type: point.type, start: point.start)
                if index < ids.count { workout.id = ids[index] }
                workout.minutes = point.minutes
                workout.distanceKm = point.distanceKm
                workout.calories = point.calories
                workout.isSample = isSample
                context.insert(workout)
                byKey[point.key] = workout
                result.added += 1
            }
        }
        try context.save()
        result.tasksCompleted = sync(in: context)
        return result
    }

    static func summary(_ result: SaveResult) -> String {
        let total = result.added + result.updated
        var text = "Saved \(total) workout\(total == 1 ? "" : "s")"
        if result.updated > 0 { text += " (\(result.added) new)" }
        text += "."
        if result.tasksCompleted > 0 {
            text += " Checked off \(result.tasksCompleted) task\(result.tasksCompleted == 1 ? "" : "s")."
        }
        return text
    }

    /// Checks off tasks that follow workouts. Safe to run any time: each
    /// workout completes a task at most once.
    /// - One-off task: completes at its first matching workout.
    /// - "N times a week" task: each matching workout is one time; a time you
    ///   ticked by hand on a day absorbs that day's first workout.
    /// - Other repeating tasks: a workout on or after the due day completes
    ///   that occurrence.
    @discardableResult
    static func sync(in context: ModelContext, calendar: Calendar = DateContext.trackerCalendar) -> Int {
        let tasks = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? [])
            .filter { $0.workoutFilter != nil && $0.completedAt == nil && $0.activePause == nil }
        guard !tasks.isEmpty else { return 0 }
        let workouts = ((try? context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.start)]))) ?? [])
            .map(\.point)
        var completed = 0
        for task in tasks {
            let since = task.workoutsSince ?? task.createdAt
            let used = Set((task.completions ?? []).compactMap(\.workoutKey))
            let matching = workouts.filter {
                $0.start >= since && $0.start <= Date() && WorkoutFilter.matches($0.type, filter: task.workoutFilter)
            }
            guard let rule = task.recurrenceRule else {
                if let first = matching.first {
                    task.completedAt = first.start
                    completed += 1
                }
                continue
            }
            if rule.mode == .timesPerPeriod {
                let byDay = Dictionary(grouping: matching) { calendar.startOfDay(for: $0.start) }
                for day in byDay.keys.sorted() {
                    let dayWorkouts = byDay[day] ?? []
                    let manual = (task.completions ?? []).filter {
                        $0.workoutKey == nil && calendar.isDate($0.completedAt, inSameDayAs: day)
                    }.count
                    let recorded = dayWorkouts.filter { used.contains($0.key) }.count
                    let needed = max(dayWorkouts.count - manual, 0) - recorded
                    for workout in dayWorkouts.filter({ !used.contains($0.key) }).prefix(max(needed, 0)) {
                        guard task.completedAt == nil else { break }
                        task.completeOccurrence(now: workout.start, calendar: calendar)?.workoutKey = workout.key
                        completed += 1
                    }
                }
            } else {
                for workout in matching where !used.contains(workout.key) {
                    guard task.completedAt == nil, let due = task.dueDate,
                          workout.start >= calendar.startOfDay(for: due) else { continue }
                    task.completeOccurrence(now: workout.start, calendar: calendar)?.workoutKey = workout.key
                    completed += 1
                }
            }
        }
        if completed > 0 { try? context.save() }
        return completed
    }
}
