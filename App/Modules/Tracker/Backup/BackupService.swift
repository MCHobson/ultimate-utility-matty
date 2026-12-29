import Foundation
import SwiftData
import TrackerCore

/// Export to and import from the JSON file (docs/IMPORT_EXPORT.md). Import
/// merges: an item whose id is already in the app is updated from the file,
/// anything else is added, and nothing is ever deleted.
@MainActor
enum BackupService {
    // MARK: Export

    /// Everything except sample data, in a stable order.
    static func makeExport(from context: ModelContext, now: Date = Date()) -> ExportFile {
        func all<T: PersistentModel>(_ type: T.Type) -> [T] { (try? context.fetch(FetchDescriptor<T>())) ?? [] }
        let goals = all(Goal.self).filter { !$0.isSample }
        let goalIDs = Set(goals.map(\.id))
        let tasks = all(TaskItem.self).filter { !$0.isSample }
        let taskIDs = Set(tasks.map(\.id))

        let categories = all(TaskCategory.self).filter { !$0.isSample }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            .map { CategoryRecord(id: $0.id, name: $0.name, colorKey: $0.colorKey, order: $0.order) }

        let goalRecords = goals.sorted(by: earliest(\.createdAt, \.id)).map { goal in
            GoalRecord(id: goal.id, title: goal.title, notes: goal.notes.nilIfEmpty, horizon: goal.horizonRaw,
                       measurement: goal.measurementRaw, targetValue: goal.targetValue, startValue: goal.startValue,
                       unit: goal.unit.nilIfEmpty, frequencyPeriod: goal.frequencyPeriodRaw, startDate: goal.startDate,
                       dueDate: goal.dueDate, status: goal.statusRaw, createdAt: goal.createdAt,
                       parentGoalID: goal.parentGoal?.id, parentMilestoneID: goal.parentMilestone?.id,
                       categoryID: goal.category?.id, milestoneGrace: goal.milestoneGrace,
                       healthMetric: goal.healthMetricRaw, workoutFilter: goal.workoutFilter.nilIfEmpty)
        }

        let milestones = goals.flatMap { $0.milestones ?? [] }
            .sorted { ($0.goal?.id.uuidString ?? "", $0.order, $0.id.uuidString) < ($1.goal?.id.uuidString ?? "", $1.order, $1.id.uuidString) }
            .map { m in
                MilestoneRecord(id: m.id, goalID: m.goal?.id, title: m.title, notes: m.notes.nilIfEmpty, dueDate: m.dueDate,
                                completedAt: m.completedAt, autoComplete: m.autoComplete, weight: m.weight,
                                order: m.order, checkpointValue: m.checkpointValue)
            }

        let taskRecords = tasks.sorted(by: earliest(\.createdAt, \.id)).map { task in
            let rule = task.recurrenceRule
            return TaskRecord(
                id: task.id, title: task.title, notes: task.notes.nilIfEmpty, priority: task.priorityRaw,
                dueDate: task.dueDate, hasDueTime: task.hasDueTime, dueIsWeek: task.dueIsWeek,
                reminderOffsetMinutes: task.reminderOffsetMinutes, completedAt: task.completedAt,
                createdAt: task.createdAt, categoryID: task.category?.id, goalID: task.goal?.id,
                milestoneID: task.milestone?.id,
                subtasks: task.sortedSubtasks.map { SubtaskRecord(id: $0.id, title: $0.title, isDone: $0.isDone) },
                recurrence: rule.map {
                    RecurrenceRecord(frequency: $0.frequency.rawValue, interval: $0.interval,
                                     weekdays: $0.weekdays.sorted(), dayOfMonth: $0.dayOfMonth, mode: $0.mode.rawValue,
                                     timesPerPeriod: $0.timesPerPeriod, endDate: $0.endDate, anchor: task.recurrenceAnchor)
                },
                completions: (task.completions ?? []).sorted(by: earliest(\.occurrenceDate, \.id)).map {
                    CompletionRecord(id: $0.id, occurrenceDate: $0.occurrenceDate, completedAt: $0.completedAt,
                                     workoutKey: $0.workoutKey)
                },
                pauses: (task.pauses ?? []).sorted(by: earliest(\.start, \.id)).map {
                    PauseRecord(id: $0.id, start: $0.start, end: $0.end)
                },
                workoutFilter: task.workoutFilter, workoutsSince: task.workoutsSince)
        }

        let entries = goals.flatMap { $0.entries ?? [] }.sorted(by: earliest(\.date, \.id)).map {
            ProgressEntryRecord(id: $0.id, goalID: $0.goal?.id, date: $0.date, value: $0.value, note: $0.note.nilIfEmpty)
        }
        let times = all(TimeEntry.self)
            .filter { entry in
                entry.task.map { taskIDs.contains($0.id) } ?? false || entry.goal.map { goalIDs.contains($0.id) } ?? false
            }
            .sorted(by: earliest(\.start, \.id))
            .map { TimeEntryRecord(id: $0.id, start: $0.start, end: $0.end, note: $0.note.nilIfEmpty,
                                   taskID: $0.task?.id, goalID: $0.goal?.id) }
        let notes = all(Note.self).filter { !$0.isSample && !$0.plainText.isEmpty }
            .sorted(by: earliest(\.createdAt, \.id))
            .map { NoteRecord(id: $0.id, text: $0.plainText, richText: $0.richText, createdAt: $0.createdAt,
                              updatedAt: $0.updatedAt, pinnedAt: $0.pinnedAt) }

        let health = all(HealthSample.self).filter { !$0.isSample }
            .sorted { ($0.metricRaw, $0.day) < ($1.metricRaw, $1.day) }
            .map { HealthSampleRecord(id: $0.id, metric: $0.metricRaw, date: $0.date, value: $0.value) }

        return ExportFile(exportedAt: now, categories: categories, goals: goalRecords, milestones: milestones,
                          tasks: taskRecords, progressEntries: entries, timeEntries: times, notes: notes,
                          healthSamples: health,
                          workouts: all(Workout.self).filter { !$0.isSample }.sorted(by: earliest(\.start, \.id)).map {
                              WorkoutRecord(id: $0.id, type: $0.type, start: $0.start, minutes: $0.minutes,
                                            distanceKm: $0.distanceKm, calories: $0.calories)
                          })
    }

    private static func earliest<T>(_ date: KeyPath<T, Date>, _ id: KeyPath<T, UUID>) -> (T, T) -> Bool {
        { ($0[keyPath: date], $0[keyPath: id].uuidString) < ($1[keyPath: date], $1[keyPath: id].uuidString) }
    }

    // MARK: Import

    static func existingIDs(in context: ModelContext) -> ExistingIDs {
        func ids<T: PersistentModel>(_ type: T.Type, _ id: (T) -> UUID) -> Set<UUID> {
            Set(((try? context.fetch(FetchDescriptor<T>())) ?? []).map(id))
        }
        return ExistingIDs(categories: ids(TaskCategory.self) { $0.id }, goals: ids(Goal.self) { $0.id },
                           milestones: ids(Milestone.self) { $0.id }, tasks: ids(TaskItem.self) { $0.id },
                           progressEntries: ids(ProgressEntry.self) { $0.id }, timeEntries: ids(TimeEntry.self) { $0.id },
                           notes: ids(Note.self) { $0.id }, healthSamples: ids(HealthSample.self) { $0.id },
                           workouts: ids(Workout.self) { $0.id })
    }

    static func apply(_ plan: ImportPlan, to context: ModelContext) throws {
        let file = plan.file
        func byID<T: PersistentModel>(_ type: T.Type, _ id: (T) -> UUID) -> [UUID: T] {
            Dictionary(((try? context.fetch(FetchDescriptor<T>())) ?? []).map { (id($0), $0) },
                       uniquingKeysWith: { first, _ in first })
        }

        // Categories
        var categories = byID(TaskCategory.self) { $0.id }
        for (index, r) in (file.categories ?? []).enumerated() {
            guard let id = r.id else { continue }
            let category = categories[id] ?? {
                let new = TaskCategory(name: r.name, colorKey: r.colorKey ?? "slate", order: categories.count + index)
                new.id = id
                context.insert(new)
                return new
            }()
            category.name = r.name
            if let colorKey = r.colorKey { category.colorKey = colorKey }
            if let order = r.order { category.order = order }
            categories[id] = category
        }

        // Goals (fields first; parents once milestones exist)
        var goals = byID(Goal.self) { $0.id }
        for r in file.goals ?? [] {
            guard let id = r.id else { continue }
            let goal = goals[id] ?? {
                let new = Goal(title: r.title)
                new.id = id
                if GoalHorizon(rawValue: r.horizon ?? "") == nil, r.parentGoalID != nil || r.parentMilestoneID != nil {
                    new.horizon = .shortTerm
                }
                context.insert(new)
                return new
            }()
            goal.title = r.title
            if let v = r.notes { goal.notes = v }
            if let v = r.horizon.flatMap(GoalHorizon.init(rawValue:)) { goal.horizon = v }
            if let v = r.measurement.flatMap(GoalMeasurement.init(rawValue:)) { goal.measurement = v }
            if let v = r.targetValue { goal.targetValue = v }
            if let v = r.startValue { goal.startValue = v }
            if let v = r.unit { goal.unit = v }
            if let v = r.frequencyPeriod.flatMap(FrequencyPeriod.init(rawValue:)) { goal.frequencyPeriod = v }
            if let v = r.startDate { goal.startDate = v }
            if let v = r.dueDate { goal.dueDate = v }
            if let v = r.status.flatMap(GoalStatus.init(rawValue:)) { goal.status = v }
            if let v = r.createdAt { goal.createdAt = v }
            if let v = r.milestoneGrace { goal.milestoneGrace = max(v, 0) }
            if let v = r.healthMetric {
                goal.healthMetricRaw = HealthMetric(rawValue: v) == nil && WorkoutSource(rawValue: v) == nil ? nil : v
            }
            if let v = r.workoutFilter { goal.workoutFilter = v }
            if let category = r.categoryID.flatMap({ categories[$0] }) { goal.category = category }
            goals[id] = goal
        }

        // Milestones
        var milestones = byID(Milestone.self) { $0.id }
        for r in file.milestones ?? [] {
            guard let id = r.id, let goalID = r.goalID, let goal = goals[goalID] else { continue }
            let milestone = milestones[id] ?? {
                let new = Milestone(title: r.title, order: goal.milestones?.count ?? 0)
                new.id = id
                context.insert(new)
                return new
            }()
            milestone.title = r.title
            milestone.goal = goal
            if let v = r.notes { milestone.notes = v }
            if let v = r.dueDate { milestone.dueDate = v }
            if let v = r.completedAt { milestone.completedAt = v }
            if let v = r.autoComplete { milestone.autoComplete = v }
            if let v = r.weight { milestone.weight = v }
            if let v = r.order { milestone.order = v }
            if let v = r.checkpointValue { milestone.checkpointValue = v }
            milestones[id] = milestone
        }

        for r in file.goals ?? [] {
            guard let id = r.id, let goal = goals[id] else { continue }
            if let parent = r.parentGoalID.flatMap({ goals[$0] }), parent !== goal {
                goal.parentGoal = parent
                goal.parentMilestone = nil
            } else if let parent = r.parentMilestoneID.flatMap({ milestones[$0] }) {
                goal.parentMilestone = parent
                goal.parentGoal = nil
            }
        }

        // Tasks
        var tasks = byID(TaskItem.self) { $0.id }
        for r in file.tasks ?? [] {
            guard let id = r.id else { continue }
            let task = tasks[id] ?? {
                let new = TaskItem(title: r.title, createdAt: r.createdAt ?? Date())
                new.id = id
                context.insert(new)
                return new
            }()
            task.title = r.title
            if let v = r.notes { task.notes = v }
            if let v = r.priority.flatMap(Priority.init(rawValue:)) { task.priority = v }
            if let v = r.dueDate { task.dueDate = v }
            if let v = r.dueIsWeek { task.dueIsWeek = v }
            if let v = r.hasDueTime { task.hasDueTime = v && !task.dueIsWeek }
            if task.dueIsWeek, let due = task.dueDate {
                task.dueDate = WeekDue.lastDay(ofWeekContaining: due, calendar: DateContext.trackerCalendar)
            } else if !task.hasDueTime, let due = task.dueDate {
                task.dueDate = Calendar.current.startOfDay(for: due)
            }
            if let v = r.reminderOffsetMinutes { task.reminderOffsetMinutes = v }
            if let v = r.workoutFilter { task.workoutFilter = v }
            if let v = r.workoutsSince { task.workoutsSince = v }
            if let v = r.completedAt { task.completedAt = v }
            if let v = r.createdAt { task.createdAt = v }
            if let category = r.categoryID.flatMap({ categories[$0] }) { task.category = category }
            if let milestone = r.milestoneID.flatMap({ milestones[$0] }) {
                task.milestone = milestone
                task.goal = nil
            } else if let goal = r.goalID.flatMap({ goals[$0] }) {
                task.goal = goal
                task.milestone = nil
            }
            if let records = r.subtasks {
                for old in task.subtasks ?? [] { context.delete(old) }
                for (order, s) in records.enumerated() {
                    let subtask = Subtask(title: s.title, isDone: s.isDone ?? false, order: order)
                    if let sid = s.id { subtask.id = sid }
                    context.insert(subtask)
                    subtask.task = task
                }
            }
            if let recurrence = r.recurrence, let frequency = RecurrenceRule.Frequency(rawValue: recurrence.frequency) {
                task.recurrenceRule = RecurrenceRule(
                    frequency: frequency, interval: recurrence.interval ?? 1,
                    weekdays: Set(recurrence.weekdays ?? []), dayOfMonth: recurrence.dayOfMonth,
                    mode: recurrence.mode.flatMap(RecurrenceRule.Mode.init(rawValue:)) ?? .fixed,
                    timesPerPeriod: recurrence.timesPerPeriod ?? 1, endDate: recurrence.endDate)
                task.recurrenceAnchor = recurrence.anchor ?? task.recurrenceAnchor ?? task.dueDate ?? task.createdAt
                task.dueIsWeek = false
                if task.dueDate == nil { task.dueDate = Calendar.current.startOfDay(for: task.recurrenceAnchor ?? Date()) }
            }
            let knownCompletions = Set((task.completions ?? []).map(\.id))
            for c in r.completions ?? [] where !(c.id.map(knownCompletions.contains) ?? false) {
                let completion = TaskCompletion(occurrenceDate: c.occurrenceDate, completedAt: c.completedAt ?? c.occurrenceDate)
                if let cid = c.id { completion.id = cid }
                completion.workoutKey = c.workoutKey
                context.insert(completion)
                completion.task = task
            }
            let knownPauses = Dictionary((task.pauses ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for p in r.pauses ?? [] {
                if let pid = p.id, let existing = knownPauses[pid] {
                    existing.start = p.start
                    existing.end = p.end
                } else {
                    let pause = PausePeriod(start: p.start, end: p.end)
                    if let pid = p.id { pause.id = pid }
                    context.insert(pause)
                    pause.task = task
                }
            }
            tasks[id] = task
        }

        // Logged values and time
        let entries = byID(ProgressEntry.self) { $0.id }
        for r in file.progressEntries ?? [] {
            guard let id = r.id, let goal = r.goalID.flatMap({ goals[$0] }) else { continue }
            let entry = entries[id] ?? {
                let new = ProgressEntry(value: r.value, date: r.date)
                new.id = id
                context.insert(new)
                return new
            }()
            entry.value = r.value
            entry.date = r.date
            if let v = r.note { entry.note = v }
            entry.goal = goal
        }
        let times = byID(TimeEntry.self) { $0.id }
        for r in file.timeEntries ?? [] {
            guard let id = r.id else { continue }
            let task = r.taskID.flatMap { tasks[$0] }
            let goal = r.goalID.flatMap { goals[$0] }
            guard task != nil || goal != nil else { continue }
            let entry = times[id] ?? {
                let new = TimeEntry(start: r.start, end: r.end)
                new.id = id
                context.insert(new)
                return new
            }()
            entry.start = r.start
            entry.end = r.end
            if let v = r.note { entry.note = v }
            entry.task = task
            entry.goal = task == nil ? goal : nil
        }

        // Notes
        let notes = byID(Note.self) { $0.id }
        for r in file.notes ?? [] {
            guard let id = r.id else { continue }
            let note = notes[id] ?? {
                let new = Note(plainText: r.text, now: r.createdAt ?? Date())
                new.id = id
                context.insert(new)
                return new
            }()
            if note.plainText != r.text || r.richText != nil {
                note.richText = r.richText
            }
            note.plainText = r.text
            if let v = r.createdAt { note.createdAt = v }
            note.updatedAt = r.updatedAt ?? note.updatedAt
            note.pinnedAt = r.pinnedAt ?? note.pinnedAt
        }

        // Health values: matched by metric and day, like Shortcuts sends them.
        let healthByMetric = Dictionary(grouping: file.healthSamples ?? [], by: \.metric)
        for (raw, records) in healthByMetric {
            guard let metric = HealthMetric(rawValue: raw) else { continue }
            let points = records.map { HealthPoint(date: $0.date, value: $0.value) }
            try HealthStore.save(points, metric: metric, in: context, keepingIDs: records.compactMap(\.id))
        }

        // Workouts: matched by type and start minute.
        let workouts = file.workouts ?? []
        if !workouts.isEmpty {
            try WorkoutStore.save(workouts.map {
                WorkoutPoint(type: $0.type, start: $0.start, minutes: $0.minutes, distanceKm: $0.distanceKm,
                             calories: $0.calories)
            }, in: context, ids: workouts.compactMap(\.id))
        }

        try context.save()
        RecurrenceSync.catchUp(in: context)
        WorkoutStore.sync(in: context)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
