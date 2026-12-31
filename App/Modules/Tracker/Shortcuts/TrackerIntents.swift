import AppIntents
import SwiftData
import TrackerCore

// Actions for Apple's Shortcuts app. With a free Apple ID the app can't read
// Health itself, but a Shortcuts automation can read Health and pass the value
// here (docs/SHORTCUTS.md). These need no special permission.

// MARK: Entities

struct GoalEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Goal" }
    static var defaultQuery: GoalEntityQuery { GoalEntityQuery() }

    var id: UUID
    var title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct GoalEntityQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [GoalEntity] {
        loggableGoals().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [GoalEntity] { loggableGoals() }

    @MainActor
    func entities(matching string: String) async throws -> [GoalEntity] {
        loggableGoals().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }

    /// Target-value and numeric goals that aren't archived.
    @MainActor
    private func loggableGoals() -> [GoalEntity] {
        let goals = (try? AppStore.sharedContainer().mainContext.fetch(FetchDescriptor<Goal>())) ?? []
        return goals
            .filter { GoalLogRules.acceptsValues($0.measurement) && $0.status != .archived }
            .sorted { $0.title < $1.title }
            .map { GoalEntity(id: $0.id, title: $0.title) }
    }
}

struct TaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Task" }
    static var defaultQuery: TaskEntityQuery { TaskEntityQuery() }

    var id: UUID
    var title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct TaskEntityQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [TaskEntity] {
        openTasks().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [TaskEntity] { openTasks() }

    @MainActor
    func entities(matching string: String) async throws -> [TaskEntity] {
        openTasks().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }

    /// Repeating tasks first (the usual automation target), then one-offs.
    @MainActor
    private func openTasks() -> [TaskEntity] {
        let tasks = (try? AppStore.sharedContainer().mainContext.fetch(
            FetchDescriptor<TaskItem>(predicate: #Predicate { $0.completedAt == nil }))) ?? []
        return tasks
            .sorted { ($0.isRecurring ? 0 : 1, $0.title) < ($1.isRecurring ? 0 : 1, $1.title) }
            .map { TaskEntity(id: $0.id, title: $0.title) }
    }
}

// MARK: Actions

struct LogGoalValueIntent: AppIntent {
    static var title: LocalizedStringResource { "Log Goal Value" }
    static var description: IntentDescription {
        IntentDescription("Logs a value, such as today's weight from Apple Health, to a target-value or numeric goal. The same value twice on one day is logged once.")
    }

    @Parameter(title: "Goal") var goal: GoalEntity
    @Parameter(title: "Value") var value: Double
    @Parameter(title: "Date", description: "Defaults to now.") var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$value) to \(\.$goal)") { \.$date }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppStore.sharedContainer().mainContext
        let goalID = goal.id
        guard let model = try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == goalID })).first else {
            return .result(dialog: "That goal no longer exists.")
        }
        let when = date ?? Date()
        let existing = (model.entries ?? []).compactMap(\.snapshot)
        if GoalLogRules.isDuplicate(value: value, at: when, existing: existing, calendar: DateContext.trackerCalendar) {
            return .result(dialog: "Already logged \(GoalSummaryText.formatted(value, unit: model.unit)) today.")
        }
        let entry = ProgressEntry(value: value, date: when)
        context.insert(entry)
        entry.goal = model
        try context.save()
        NotificationService.shared.refresh()
        return .result(dialog: "Logged \(GoalSummaryText.formatted(value, unit: model.unit)) to \(model.title).")
    }
}

/// The Health metrics, as Shortcuts shows them.
enum HealthMetricChoice: String, AppEnum {
    case named, workouts, weight, bodyFat, steps, activeEnergy, restingEnergy, dietaryEnergy, protein, carbs, fat, bloodOxygen

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Health metric" }
    static var caseDisplayRepresentations: [HealthMetricChoice: DisplayRepresentation] {
        [
            .named: "Several (by name)",
            .workouts: "Workouts",
            .weight: "Weight",
            .bodyFat: "Body fat",
            .steps: "Steps",
            .activeEnergy: "Active energy",
            .restingEnergy: "Resting energy",
            .dietaryEnergy: "Dietary energy",
            .protein: "Protein",
            .carbs: "Carbohydrates",
            .fat: "Total fat",
            .bloodOxygen: "Blood oxygen",
        ]
    }

    var metric: HealthMetric { HealthMetric(rawValue: rawValue) ?? .steps }
}

struct SaveHealthDataIntent: AppIntent {
    static var title: LocalizedStringResource { "Save Health Data" }
    static var description: IntentDescription {
        IntentDescription("Saves Apple Health samples to Utility's Health page: all the values, then all their dates (one per line), as Find Health Samples gives them. One value is kept per day, so sending the same days again updates them. Choose Several (by name) to send many metrics at once, each value named (“Steps - 8000 : 2026-12-24”). For Workouts, send a table (Activity | Start Time | Duration | Distance | Calories) or a list of types and start times.")
    }

    @Parameter(title: "Metric") var metric: HealthMetricChoice
    @Parameter(title: "Data", description: "The values and their dates. With Several (by name), put the metric's name before each value: “Steps - 8000 : 2026-12-24 Weight - 205.4 : 2026-12-24”.",
               inputOptions: String.IntentInputOptions(multiline: true))
    var data: String

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$data) as \(\.$metric)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppStore.sharedContainer().mainContext
        if metric == .workouts {
            do {
                let result = try WorkoutStore.save(WorkoutParser.parse(data), in: context)
                NotificationService.shared.refresh()
                return .result(dialog: "\(WorkoutStore.summary(result))")
            } catch let error as WorkoutDataError {
                throw HealthIntentError(message: error.message)
            }
        }
        do {
            if metric == .named {
                var lines: [String] = []
                for (named, points) in try HealthNames.parse(data) {
                    let result = try HealthStore.save(points, metric: named, in: context)
                    lines.append(HealthStore.summary(result, metric: named))
                }
                NotificationService.shared.refresh()
                return .result(dialog: "\(lines.joined(separator: "\n"))")
            }
            // Names in the data must match the chosen metric.
            let chosen = metric.metric
            if let other = HealthNames.names(in: data).first(where: { HealthNames.metric($0).map { $0 != chosen } ?? false }) {
                throw HealthDataError.otherMetric(named: other, chosen: chosen.title)
            }
            let points = try HealthDataParser.parse(data)
            let result = try HealthStore.save(points, metric: chosen, in: context)
            NotificationService.shared.refresh()
            return .result(dialog: "\(HealthStore.summary(result, metric: chosen))")
        } catch let error as HealthDataError {
            throw HealthIntentError(message: error.message)
        }
    }
}

struct HealthIntentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource { "Complete Task" }
    static var description: IntentDescription {
        IntentDescription("Checks off a task. A repeating task is checked off for today; running it again the same day does nothing, so it never undoes a completion.")
    }

    @Parameter(title: "Task") var task: TaskEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Complete \(\.$task)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppStore.sharedContainer().mainContext
        let taskID = task.id
        guard let model = try context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == taskID })).first else {
            return .result(dialog: "That task no longer exists.")
        }
        let alreadyDone = model.isRecurring ? model.completionToday() != nil : model.completedAt != nil
        if alreadyDone {
            return .result(dialog: "\(model.title) is already done today.")
        }
        model.toggleCompleted()
        try context.save()
        NotificationService.shared.refresh()
        return .result(dialog: "Checked off \(model.title).")
    }
}

struct TrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogGoalValueIntent(), phrases: ["Log a goal value in \(.applicationName)"],
                    shortTitle: "Log Goal Value", systemImageName: "scalemass")
        AppShortcut(intent: CompleteTaskIntent(), phrases: ["Complete a task in \(.applicationName)"],
                    shortTitle: "Complete Task", systemImageName: "checkmark.circle")
        AppShortcut(intent: SaveHealthDataIntent(), phrases: ["Save Health data in \(.applicationName)"],
                    shortTitle: "Save Health Data", systemImageName: "heart.text.square")
    }
}
