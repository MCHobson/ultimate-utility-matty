import Foundation

/// The JSON file that "Export" writes and "Import" reads (docs/IMPORT_EXPORT.md).
///
/// It mirrors what the app stores, linked by id. For hand-written files almost
/// everything is optional: an item without an `id` gets a new one, and a field
/// that's left out keeps its current value (or the default, for a new item).
public struct ExportFile: Codable, Equatable, Sendable {
    public static let formatName = "utility-export"
    public static let currentVersion = 1

    public var format: String?
    public var version: Int?
    public var exportedAt: Date?
    public var categories: [CategoryRecord]?
    public var goals: [GoalRecord]?
    public var milestones: [MilestoneRecord]?
    public var tasks: [TaskRecord]?
    public var progressEntries: [ProgressEntryRecord]?
    public var timeEntries: [TimeEntryRecord]?
    public var notes: [NoteRecord]?
    public var healthSamples: [HealthSampleRecord]?
    public var workouts: [WorkoutRecord]?

    public init(exportedAt: Date? = nil, categories: [CategoryRecord] = [], goals: [GoalRecord] = [],
                milestones: [MilestoneRecord] = [], tasks: [TaskRecord] = [],
                progressEntries: [ProgressEntryRecord] = [], timeEntries: [TimeEntryRecord] = [],
                notes: [NoteRecord] = [], healthSamples: [HealthSampleRecord] = [], workouts: [WorkoutRecord] = []) {
        self.workouts = workouts
        format = Self.formatName
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.categories = categories
        self.goals = goals
        self.milestones = milestones
        self.tasks = tasks
        self.progressEntries = progressEntries
        self.timeEntries = timeEntries
        self.notes = notes
        self.healthSamples = healthSamples
    }
}

public struct CategoryRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var name: String
    public var colorKey: String?
    public var order: Int?

    public init(id: UUID? = nil, name: String, colorKey: String? = nil, order: Int? = nil) {
        self.id = id; self.name = name; self.colorKey = colorKey; self.order = order
    }
}

public struct GoalRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var title: String
    public var notes: String?
    /// "longTerm" or "shortTerm".
    public var horizon: String?
    /// "milestoneBased", "taskBased", "targetValue", "numeric", "duration", "frequency" or "habitBased".
    public var measurement: String?
    public var targetValue: Double?
    public var startValue: Double?
    public var unit: String?
    /// "week" or "month", for frequency goals.
    public var frequencyPeriod: String?
    public var startDate: Date?
    public var dueDate: Date?
    /// "active", "paused", "completed" or "archived".
    public var status: String?
    public var createdAt: Date?
    public var parentGoalID: UUID?
    public var parentMilestoneID: UUID?
    public var categoryID: UUID?
    /// How far a value may move back past a reached milestone before it un-checks.
    public var milestoneGrace: Double?
    /// A `HealthMetric` raw value ("weight", "steps"…) or a workout source
    /// ("workoutCount", "workoutMinutes", "workoutDistance").
    public var healthMetric: String?
    /// For workout sources: only this type counts (empty = any).
    public var workoutFilter: String?

    public init(id: UUID? = nil, title: String, notes: String? = nil, horizon: String? = nil,
                measurement: String? = nil, targetValue: Double? = nil, startValue: Double? = nil,
                unit: String? = nil, frequencyPeriod: String? = nil, startDate: Date? = nil, dueDate: Date? = nil,
                status: String? = nil, createdAt: Date? = nil, parentGoalID: UUID? = nil,
                parentMilestoneID: UUID? = nil, categoryID: UUID? = nil, milestoneGrace: Double? = nil,
                healthMetric: String? = nil, workoutFilter: String? = nil) {
        self.workoutFilter = workoutFilter
        self.categoryID = categoryID; self.milestoneGrace = milestoneGrace; self.healthMetric = healthMetric
        self.id = id; self.title = title; self.notes = notes; self.horizon = horizon
        self.measurement = measurement; self.targetValue = targetValue; self.startValue = startValue
        self.unit = unit; self.frequencyPeriod = frequencyPeriod; self.startDate = startDate
        self.dueDate = dueDate; self.status = status; self.createdAt = createdAt
        self.parentGoalID = parentGoalID; self.parentMilestoneID = parentMilestoneID
    }
}

public struct MilestoneRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    /// The goal it belongs to (required: milestones always belong to a goal).
    public var goalID: UUID?
    public var title: String
    public var notes: String?
    public var dueDate: Date?
    public var completedAt: Date?
    public var autoComplete: Bool?
    public var weight: Double?
    public var order: Int?
    public var checkpointValue: Double?

    public init(id: UUID? = nil, goalID: UUID?, title: String, notes: String? = nil, dueDate: Date? = nil,
                completedAt: Date? = nil, autoComplete: Bool? = nil, weight: Double? = nil, order: Int? = nil,
                checkpointValue: Double? = nil) {
        self.notes = notes
        self.id = id; self.goalID = goalID; self.title = title; self.dueDate = dueDate
        self.completedAt = completedAt; self.autoComplete = autoComplete; self.weight = weight
        self.order = order; self.checkpointValue = checkpointValue
    }
}

public struct TaskRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var title: String
    public var notes: String?
    /// 0 none, 1 low, 2 medium, 3 high.
    public var priority: Int?
    public var dueDate: Date?
    public var hasDueTime: Bool?
    public var dueIsWeek: Bool?
    public var reminderOffsetMinutes: Int?
    public var completedAt: Date?
    public var createdAt: Date?
    public var categoryID: UUID?
    public var goalID: UUID?
    public var milestoneID: UUID?
    public var subtasks: [SubtaskRecord]?
    public var recurrence: RecurrenceRecord?
    public var completions: [CompletionRecord]?
    public var pauses: [PauseRecord]?
    /// Completes from Health workouts: "" = any workout, or a type ("Running").
    public var workoutFilter: String?
    /// Workouts from this moment count.
    public var workoutsSince: Date?

    public init(id: UUID? = nil, title: String, notes: String? = nil, priority: Int? = nil, dueDate: Date? = nil,
                hasDueTime: Bool? = nil, dueIsWeek: Bool? = nil, reminderOffsetMinutes: Int? = nil,
                completedAt: Date? = nil, createdAt: Date? = nil, categoryID: UUID? = nil, goalID: UUID? = nil,
                milestoneID: UUID? = nil, subtasks: [SubtaskRecord]? = nil, recurrence: RecurrenceRecord? = nil,
                completions: [CompletionRecord]? = nil, pauses: [PauseRecord]? = nil,
                workoutFilter: String? = nil, workoutsSince: Date? = nil) {
        self.workoutFilter = workoutFilter; self.workoutsSince = workoutsSince
        self.id = id; self.title = title; self.notes = notes; self.priority = priority; self.dueDate = dueDate
        self.hasDueTime = hasDueTime; self.dueIsWeek = dueIsWeek; self.reminderOffsetMinutes = reminderOffsetMinutes
        self.completedAt = completedAt; self.createdAt = createdAt; self.categoryID = categoryID
        self.goalID = goalID; self.milestoneID = milestoneID; self.subtasks = subtasks
        self.recurrence = recurrence; self.completions = completions; self.pauses = pauses
    }
}

public struct SubtaskRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var title: String
    public var isDone: Bool?

    public init(id: UUID? = nil, title: String, isDone: Bool? = nil) {
        self.id = id; self.title = title; self.isDone = isDone
    }
}

public struct RecurrenceRecord: Codable, Equatable, Sendable {
    /// "daily", "weekly" or "monthly".
    public var frequency: String
    public var interval: Int?
    /// 1 = Sunday … 7 = Saturday.
    public var weekdays: [Int]?
    public var dayOfMonth: Int?
    /// "fixed", "afterCompletion" or "timesPerPeriod".
    public var mode: String?
    public var timesPerPeriod: Int?
    public var endDate: Date?
    public var anchor: Date?

    public init(frequency: String, interval: Int? = nil, weekdays: [Int]? = nil, dayOfMonth: Int? = nil,
                mode: String? = nil, timesPerPeriod: Int? = nil, endDate: Date? = nil, anchor: Date? = nil) {
        self.frequency = frequency; self.interval = interval; self.weekdays = weekdays
        self.dayOfMonth = dayOfMonth; self.mode = mode; self.timesPerPeriod = timesPerPeriod
        self.endDate = endDate; self.anchor = anchor
    }
}

public struct CompletionRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var occurrenceDate: Date
    public var completedAt: Date?
    /// Set when a workout completed it.
    public var workoutKey: String?

    public init(id: UUID? = nil, occurrenceDate: Date, completedAt: Date? = nil, workoutKey: String? = nil) {
        self.workoutKey = workoutKey
        self.id = id; self.occurrenceDate = occurrenceDate; self.completedAt = completedAt
    }
}

public struct PauseRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var start: Date
    public var end: Date?

    public init(id: UUID? = nil, start: Date, end: Date? = nil) {
        self.id = id; self.start = start; self.end = end
    }
}

public struct ProgressEntryRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var goalID: UUID?
    public var date: Date
    public var value: Double
    public var note: String?

    public init(id: UUID? = nil, goalID: UUID?, date: Date, value: Double, note: String? = nil) {
        self.id = id; self.goalID = goalID; self.date = date; self.value = value; self.note = note
    }
}

public struct TimeEntryRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var start: Date
    public var end: Date?
    public var note: String?
    public var taskID: UUID?
    public var goalID: UUID?

    public init(id: UUID? = nil, start: Date, end: Date? = nil, note: String? = nil, taskID: UUID? = nil,
                goalID: UUID? = nil) {
        self.id = id; self.start = start; self.end = end; self.note = note; self.taskID = taskID; self.goalID = goalID
    }
}

public struct NoteRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    /// The note's text (the first line is its title).
    public var text: String
    /// The formatted version (RTF), as base64. Optional.
    public var richText: Data?
    public var createdAt: Date?
    public var updatedAt: Date?
    public var pinnedAt: Date?

    public init(id: UUID? = nil, text: String, richText: Data? = nil, createdAt: Date? = nil,
                updatedAt: Date? = nil, pinnedAt: Date? = nil) {
        self.id = id; self.text = text; self.richText = richText; self.createdAt = createdAt
        self.updatedAt = updatedAt; self.pinnedAt = pinnedAt
    }
}

/// One day of an Apple Health metric. Imported samples are matched by metric
/// and day, like data sent from Shortcuts.
public struct HealthSampleRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    /// A `HealthMetric` raw value: "weight", "steps", "protein"…
    public var metric: String
    public var date: Date
    public var value: Double

    public init(id: UUID? = nil, metric: String, date: Date, value: Double) {
        self.id = id; self.metric = metric; self.date = date; self.value = value
    }
}

/// One workout. Imported workouts are matched by type and start minute.
public struct WorkoutRecord: Codable, Equatable, Sendable {
    public var id: UUID?
    public var type: String
    public var start: Date
    public var minutes: Double?
    public var distanceKm: Double?
    public var calories: Double?

    public init(id: UUID? = nil, type: String, start: Date, minutes: Double? = nil, distanceKm: Double? = nil,
                calories: Double? = nil) {
        self.id = id; self.type = type; self.start = start; self.minutes = minutes
        self.distanceKm = distanceKm; self.calories = calories
    }
}
