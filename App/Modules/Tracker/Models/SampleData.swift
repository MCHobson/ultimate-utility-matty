import Foundation
import SwiftData

/// "Load sample data" / "Remove sample data" on the Today tab: the demo goals,
/// tasks, habits and notes, tagged so removing them never touches the user's own.
@MainActor
enum SampleData {
    static func isLoaded(in context: ModelContext) -> Bool {
        let tasks = (try? context.fetchCount(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.isSample }))) ?? 0
        let goals = (try? context.fetchCount(FetchDescriptor<Goal>(predicate: #Predicate { $0.isSample }))) ?? 0
        return tasks + goals > 0
    }

    static func load(into context: ModelContext, now: Date = Date()) {
        // Save first, so only what the seed inserts gets tagged.
        try? context.save()
        DemoData.seed(into: context, now: now)
        for model in context.insertedModelsArray {
            if let task = model as? TaskItem {
                task.isSample = true
                task.reminderOffsetMinutes = nil  // no real notifications for sample tasks
            } else if let goal = model as? Goal {
                goal.isSample = true
            } else if let category = model as? TaskCategory {
                category.isSample = true
            } else if let note = model as? Note {
                note.isSample = true
            } else if let sample = model as? HealthSample {
                sample.isSample = true
            } else if let workout = model as? Workout {
                workout.isSample = true
            }
        }
        // The demo has a timer running; it mustn't run alongside the user's own.
        for entry in context.insertedModelsArray.compactMap({ $0 as? TimeEntry }) where entry.end == nil {
            entry.end = now
        }
        try? context.save()
        RecurrenceSync.catchUp(in: context, now: now)
    }

    /// Deletes sample tasks, goals and categories. Their own milestones, logs
    /// and completions go with them; the user's tasks linked to a sample goal or
    /// category are kept and unlinked.
    static func remove(from context: ModelContext) {
        for task in (try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(task)
        }
        for goal in (try? context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(goal)
        }
        for category in (try? context.fetch(FetchDescriptor<TaskCategory>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(category)
        }
        for note in (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(note)
        }
        for sample in (try? context.fetch(FetchDescriptor<HealthSample>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(sample)
        }
        for workout in (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.isSample }))) ?? [] {
            context.delete(workout)
        }
        try? context.save()
    }
}
