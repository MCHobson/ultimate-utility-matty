import Foundation
import SwiftData

/// Version 1 of the Tracker's stored data.
///
/// Rules so iCloud sync can be switched on later without a migration
/// (PLAN.md §3): every property has a default or is optional, no unique
/// constraints, every relationship is optional.
enum TrackerSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [TaskItem.self, Subtask.self, TaskCategory.self, Goal.self, Milestone.self, ProgressEntry.self, TimeEntry.self,
         TaskCompletion.self, PausePeriod.self, Note.self, HealthSample.self, Workout.self]
    }

    @Model
    final class TaskItem {
        var id: UUID = UUID()
        /// Added by "Load sample data"; "Remove sample data" deletes it.
        var isSample: Bool = false
        var title: String = ""
        var notes: String = ""
        /// `Priority.rawValue` from TrackerCore.
        var priorityRaw: Int = 0
        var dueDate: Date?
        var hasDueTime: Bool = false
        /// Due sometime in the week ending on `dueDate`.
        var dueIsWeek: Bool = false
        /// Minutes before the due moment to send a reminder; nil = none.
        var reminderOffsetMinutes: Int?
        /// Completes from Health workouts: nil = off, "" = any workout,
        /// otherwise only that type ("Running").
        var workoutFilter: String?
        /// Workouts from this moment on count (set when the link is turned on).
        var workoutsSince: Date?
        var completedAt: Date?
        var createdAt: Date = Date()
        var category: TaskCategory?
        @Relationship(deleteRule: .cascade, inverse: \Subtask.task)
        var subtasks: [Subtask]? = []
        /// Counts toward this goal *or* this milestone, never both.
        var goal: Goal?
        var milestone: Milestone?
        @Relationship(deleteRule: .cascade, inverse: \TimeEntry.task)
        var timeEntries: [TimeEntry]? = []

        // Repeating (PLAN.md §3). `recurrenceFrequencyRaw == nil` means one-off.
        /// `RecurrenceRule.Frequency.rawValue`
        var recurrenceFrequencyRaw: String?
        var recurrenceInterval: Int = 1
        /// Weekly: comma-separated `Calendar` weekdays, e.g. "2,4,6".
        var recurrenceWeekdaysRaw: String = ""
        var recurrenceDayOfMonth: Int?
        /// `RecurrenceRule.Mode.rawValue`
        var recurrenceModeRaw: String = "fixed"
        /// "times per week/month" mode: completions needed in each round.
        var recurrenceTimesPerPeriod: Int = 1
        var recurrenceEnd: Date?
        /// The first due date; a fixed schedule counts from here.
        var recurrenceAnchor: Date?
        @Relationship(deleteRule: .cascade, inverse: \TaskCompletion.task)
        var completions: [TaskCompletion]? = []
        @Relationship(deleteRule: .cascade, inverse: \PausePeriod.task)
        var pauses: [PausePeriod]? = []

        init(title: String, createdAt: Date = Date()) {
            self.title = title
            self.createdAt = createdAt
        }
    }

    @Model
    final class Subtask {
        var id: UUID = UUID()
        var title: String = ""
        var isDone: Bool = false
        var order: Int = 0
        var task: TaskItem?

        init(title: String, isDone: Bool = false, order: Int) {
            self.title = title
            self.isDone = isDone
            self.order = order
        }
    }

    @Model
    final class TaskCategory {
        var id: UUID = UUID()
        /// Added by "Load sample data"; "Remove sample data" deletes it.
        var isSample: Bool = false
        var name: String = ""
        /// A `CategoryPalette` key from TrackerCore.
        var colorKey: String = "slate"
        var order: Int = 0
        @Relationship(deleteRule: .nullify, inverse: \TaskItem.category)
        var tasks: [TaskItem]? = []
        @Relationship(deleteRule: .nullify, inverse: \Goal.category)
        var goals: [Goal]? = []

        init(name: String, colorKey: String, order: Int) {
            self.name = name
            self.colorKey = colorKey
            self.order = order
        }
    }
}

extension TrackerSchemaV1 {
    @Model
    final class Goal {
        var id: UUID = UUID()
        /// Added by "Load sample data"; "Remove sample data" deletes it.
        var isSample: Bool = false
        var title: String = ""
        var notes: String = ""
        /// `GoalHorizon.rawValue`
        var horizonRaw: String = "longTerm"
        /// `GoalMeasurement.rawValue`
        var measurementRaw: String = "milestoneBased"
        var targetValue: Double?
        var startValue: Double?
        /// Free text: "$", "lbs", "pages"…
        var unit: String = ""
        /// `FrequencyPeriod.rawValue`
        var frequencyPeriodRaw: String = "week"
        var startDate: Date = Date()
        var dueDate: Date?
        /// `GoalStatus.rawValue`
        var statusRaw: String = "active"
        var createdAt: Date = Date()
        var category: TaskCategory?
        /// Value milestones un-check once the value moves back past them by
        /// more than this (goal's unit).
        var milestoneGrace: Double = 0
        /// `HealthMetric.rawValue` or `WorkoutSource.rawValue`: progress
        /// comes from that Health data.
        var healthMetricRaw: String?
        /// For workout sources: only this type counts ("" = any workout).
        var workoutFilter: String = ""

        /// Short-term goals only: under a long-term goal *or* a milestone.
        var parentGoal: Goal?
        var parentMilestone: Milestone?
        /// Deleting a goal keeps its short-term goals; they become standalone.
        @Relationship(deleteRule: .nullify, inverse: \Goal.parentGoal)
        var childGoals: [Goal]? = []
        @Relationship(deleteRule: .cascade, inverse: \Milestone.goal)
        var milestones: [Milestone]? = []
        /// Deleting a goal keeps its tasks; they become unlinked.
        @Relationship(deleteRule: .nullify, inverse: \TaskItem.goal)
        var tasks: [TaskItem]? = []
        @Relationship(deleteRule: .cascade, inverse: \ProgressEntry.goal)
        var entries: [ProgressEntry]? = []
        @Relationship(deleteRule: .cascade, inverse: \TimeEntry.goal)
        var timeEntries: [TimeEntry]? = []

        init(title: String) {
            self.title = title
        }
    }

    @Model
    final class Milestone {
        var id: UUID = UUID()
        var title: String = ""
        var dueDate: Date?
        var notes: String = ""
        var completedAt: Date?
        var autoComplete: Bool = true
        var weight: Double = 1
        var order: Int = 0
        /// Target-value / numeric goals: completes when the log reaches this.
        var checkpointValue: Double?
        /// Always set in practice: milestones belong to a goal.
        var goal: Goal?
        @Relationship(deleteRule: .nullify, inverse: \Goal.parentMilestone)
        var childGoals: [Goal]? = []
        @Relationship(deleteRule: .nullify, inverse: \TaskItem.milestone)
        var tasks: [TaskItem]? = []

        init(title: String, order: Int) {
            self.title = title
            self.order = order
        }
    }

    @Model
    final class ProgressEntry {
        var id: UUID = UUID()
        var date: Date = Date()
        var value: Double = 0
        var note: String = ""
        var goal: Goal?

        init(value: Double, date: Date) {
            self.value = value
            self.date = date
        }
    }

    @Model
    final class TimeEntry {
        var id: UUID = UUID()
        var start: Date = Date()
        /// nil while a timer is running.
        var end: Date?
        var note: String = ""
        var task: TaskItem?
        var goal: Goal?

        init(start: Date, end: Date?) {
            self.start = start
            self.end = end
        }
    }
}

extension TrackerSchemaV1 {
    /// One completion of a repeating task.
    @Model
    final class TaskCompletion {
        var id: UUID = UUID()
        /// The due date of the occurrence it satisfies.
        var occurrenceDate: Date = Date()
        var completedAt: Date = Date()
        /// Set when a Health workout completed it (`WorkoutPoint.key`).
        var workoutKey: String?
        var task: TaskItem?

        init(occurrenceDate: Date, completedAt: Date) {
            self.occurrenceDate = occurrenceDate
            self.completedAt = completedAt
        }
    }

    /// A pause of a repeating task (vacation, sickness). No end while paused.
    @Model
    final class PausePeriod {
        var id: UUID = UUID()
        var start: Date = Date()
        var end: Date?
        var task: TaskItem?

        init(start: Date, end: Date? = nil) {
            self.start = start
            self.end = end
        }
    }
}

extension TrackerSchemaV1 {

    /// A note in the Notes tab. The formatted text is stored as RTF; the plain
    /// text alongside it is for the list, titles and search.
    @Model
    final class Note {
        var id: UUID = UUID()
        /// Added by "Load sample data"; "Remove sample data" deletes it.
        var isSample: Bool = false
        var richText: Data?
        var plainText: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var pinnedAt: Date?

        init(plainText: String = "", richText: Data? = nil, now: Date = Date()) {
            self.plainText = plainText
            self.richText = richText
            self.createdAt = now
            self.updatedAt = now
        }
    }
}

extension TrackerSchemaV1 {
    /// One day's value of an Apple Health metric, sent from Shortcuts.
    @Model
    final class HealthSample {
        var id: UUID = UUID()
        var isSample: Bool = false
        /// `HealthMetric.rawValue`
        var metricRaw: String = "steps"
        /// Start of the day: one sample per metric per day.
        var day: Date = Date()
        /// When it was measured (the day itself for date-only data).
        var date: Date = Date()
        var value: Double = 0
        var updatedAt: Date = Date()

        init(metric: String, day: Date, date: Date, value: Double) {
            self.metricRaw = metric
            self.day = day
            self.date = date
            self.value = value
        }
    }
}

extension TrackerSchemaV1 {
    /// A workout from Apple Health, sent from Shortcuts. Matched by type and
    /// start minute, so sending it again updates it.
    @Model
    final class Workout {
        var id: UUID = UUID()
        var isSample: Bool = false
        var type: String = "Workout"
        var start: Date = Date()
        var minutes: Double?
        var distanceKm: Double?
        var calories: Double?

        init(type: String, start: Date) {
            self.type = type
            self.start = start
        }
    }
}

enum TrackerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [TrackerSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias TaskItem = TrackerSchemaV1.TaskItem
typealias Subtask = TrackerSchemaV1.Subtask
typealias TaskCategory = TrackerSchemaV1.TaskCategory
typealias Goal = TrackerSchemaV1.Goal
typealias Milestone = TrackerSchemaV1.Milestone
typealias ProgressEntry = TrackerSchemaV1.ProgressEntry
typealias TimeEntry = TrackerSchemaV1.TimeEntry
typealias TaskCompletion = TrackerSchemaV1.TaskCompletion
typealias PausePeriod = TrackerSchemaV1.PausePeriod
typealias Note = TrackerSchemaV1.Note
typealias HealthSample = TrackerSchemaV1.HealthSample
typealias Workout = TrackerSchemaV1.Workout
