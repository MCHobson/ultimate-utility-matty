import Foundation
import SwiftData
import TrackerCore

/// Starting and stopping timers. A running timer is a `TimeEntry` with no end,
/// so it survives the app being closed.
enum TimerActions {
    static func runningEntries(in context: ModelContext) -> [TimeEntry] {
        let descriptor = FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.end == nil })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Only one timer runs at a time: starting one stops any other.
    static func start(task: TaskItem, in context: ModelContext, now: Date = Date()) {
        stopAll(in: context, now: now)
        let entry = TimeEntry(start: now, end: nil)
        context.insert(entry)
        entry.task = task
    }

    static func start(goal: Goal, in context: ModelContext, now: Date = Date()) {
        stopAll(in: context, now: now)
        let entry = TimeEntry(start: now, end: nil)
        context.insert(entry)
        entry.goal = goal
    }

    static func stop(_ entry: TimeEntry, now: Date = Date()) {
        entry.end = max(now, entry.start)
    }

    static func stopAll(in context: ModelContext, now: Date = Date()) {
        for entry in runningEntries(in: context) { stop(entry, now: now) }
    }

    static func runningEntry(for task: TaskItem) -> TimeEntry? {
        (task.timeEntries ?? []).first { $0.end == nil }
    }

    static func runningEntry(for goal: Goal) -> TimeEntry? {
        (goal.timeEntries ?? []).first { $0.end == nil }
    }

    static func toggle(task: TaskItem, in context: ModelContext) {
        if let running = runningEntry(for: task) {
            stop(running)
        } else {
            start(task: task, in: context)
        }
    }
}

extension TimeEntry {
    /// What the entry is logged against, for display.
    var targetTitle: String {
        task?.title ?? goal?.title ?? "Deleted item"
    }
}
