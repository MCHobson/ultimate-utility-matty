import Foundation

public enum ImportError: Error, Equatable, Sendable {
    case unreadable(String)
    case notAnExport
    case newerVersion(Int)

    public var message: String {
        switch self {
        case .unreadable(let detail): "This file isn't valid JSON for Utility. \(detail)"
        case .notAnExport: "This JSON file isn't a Utility export."
        case .newerVersion(let version): "This file was made by a newer version of Utility (format \(version)). Update the app first."
        }
    }
}

public enum ExportCodec {
    public static func encode(_ file: ExportFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Milliseconds, so times survive an export and import.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var container = encoder.singleValueContainer()
            try container.encode(formatter.string(from: date))
        }
        return try encoder.encode(file)
    }

    /// Reads an export. Dates may be full ISO 8601 ("2026-12-27T15:00:00Z")
    /// or just a day ("2026-12-27", read as the start of that day in
    /// `timeZone`). A file without a "format" is accepted if it has any items.
    public static func decode(_ data: Data, timeZone: TimeZone = .current) throws -> ExportFile {
        try read(data, timeZone: timeZone).file
    }

    /// Like `decode`, and also returns notes about field names it translated
    /// and fields it couldn't use (see `FileNormalizer`).
    public static func read(_ data: Data, timeZone: TimeZone = .current, now: Date = Date()) throws -> (file: ExportFile, notes: [String]) {
        let normalized = FileNormalizer.normalize(data, now: now)
        return (try decodeExact(normalized.data, timeZone: timeZone), normalized.notes)
    }

    static func decodeExact(_ data: Data, timeZone: TimeZone) throws -> ExportFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = parseDate(text, timeZone: timeZone) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unreadable date \"\(text)\"")
        }
        let file: ExportFile
        do {
            file = try decoder.decode(ExportFile.self, from: data)
        } catch let error as DecodingError {
            throw ImportError.unreadable(describe(error))
        } catch {
            throw ImportError.unreadable(error.localizedDescription)
        }
        if let format = file.format, format != ExportFile.formatName { throw ImportError.notAnExport }
        if let version = file.version, version > ExportFile.currentVersion { throw ImportError.newerVersion(version) }
        if file.format == nil && file.itemCount == 0 { throw ImportError.notAnExport }
        return file
    }

    static func parseDate(_ text: String, timeZone: TimeZone) -> Date? {
        let full = ISO8601DateFormatter()
        if let date = full.date(from: text) { return date }
        full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = full.date(from: text) { return date }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = timeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] {
            day.dateFormat = format
            if let date = day.date(from: text) { return date }
        }
        return nil
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
        }
        switch error {
        case .keyNotFound(let key, let context): return "Missing \"\(key.stringValue)\" at \(path(context))."
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "Wrong kind of value at \(path(context))."
        case .dataCorrupted(let context): return context.debugDescription + (path(context).isEmpty ? "" : " at \(path(context)).")
        @unknown default: return ""
        }
    }
}

extension ExportFile {
    public var itemCount: Int {
        let counts: [Int] = [categories?.count ?? 0, goals?.count ?? 0, milestones?.count ?? 0, tasks?.count ?? 0,
                             progressEntries?.count ?? 0, timeEntries?.count ?? 0, notes?.count ?? 0,
                             healthSamples?.count ?? 0, workouts?.count ?? 0]
        return counts.reduce(0, +)
    }

    /// The same file with an id on every item that lacked one, so links can
    /// be checked and the import is repeatable.
    public func withIDs(make: () -> UUID = UUID.init) -> ExportFile {
        var file = self
        file.categories = categories?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.goals = goals?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.milestones = milestones?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.tasks = tasks?.map { task in
            var r = task
            r.id = r.id ?? make()
            r.subtasks = r.subtasks?.map { var s = $0; s.id = s.id ?? make(); return s }
            r.completions = r.completions?.map { var c = $0; c.id = c.id ?? make(); return c }
            r.pauses = r.pauses?.map { var p = $0; p.id = p.id ?? make(); return p }
            return r
        }
        file.progressEntries = progressEntries?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.timeEntries = timeEntries?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.notes = notes?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.healthSamples = healthSamples?.map { var r = $0; r.id = r.id ?? make(); return r }
        file.workouts = workouts?.map { var r = $0; r.id = r.id ?? make(); return r }
        return file
    }
}

/// The ids already in the app, by kind.
public struct ExistingIDs: Sendable {
    public var categories: Set<UUID>
    public var goals: Set<UUID>
    public var milestones: Set<UUID>
    public var tasks: Set<UUID>
    public var progressEntries: Set<UUID>
    public var timeEntries: Set<UUID>
    public var notes: Set<UUID>
    public var healthSamples: Set<UUID>
    public var workouts: Set<UUID>

    public init(categories: Set<UUID> = [], goals: Set<UUID> = [], milestones: Set<UUID> = [], tasks: Set<UUID> = [],
                progressEntries: Set<UUID> = [], timeEntries: Set<UUID> = [], notes: Set<UUID> = [],
                healthSamples: Set<UUID> = [], workouts: Set<UUID> = []) {
        self.healthSamples = healthSamples; self.workouts = workouts
        self.categories = categories; self.goals = goals; self.milestones = milestones; self.tasks = tasks
        self.progressEntries = progressEntries; self.timeEntries = timeEntries; self.notes = notes
    }
}

/// What an import will do, shown before it runs.
public struct ImportPlan: Equatable, Sendable {
    public struct Count: Equatable, Sendable {
        public var new = 0
        public var updated = 0
        public var total: Int { new + updated }
    }

    /// The file to apply: every item has an id, and broken links are removed.
    public var file: ExportFile
    public var counts: [(kind: String, count: Count)] { rows }
    /// Things that will be skipped or unlinked, in plain words.
    public var warnings: [String]
    private var rows: [(kind: String, count: Count)]

    public static func == (lhs: ImportPlan, rhs: ImportPlan) -> Bool {
        lhs.file == rhs.file && lhs.warnings == rhs.warnings
            && lhs.rows.map(\.kind) == rhs.rows.map(\.kind) && lhs.rows.map(\.count) == rhs.rows.map(\.count)
    }

    /// "3 goals (1 new, 2 updated) · 12 tasks (12 new)"
    public var summary: String {
        rows.filter { $0.count.total > 0 }.map { row in
            var parts: [String] = []
            if row.count.new > 0 { parts.append("\(row.count.new) new") }
            if row.count.updated > 0 { parts.append("\(row.count.updated) updated") }
            let kind = row.count.total == 1 ? row.kind : Self.plural(row.kind)
            return "\(row.count.total) \(kind) (\(parts.joined(separator: ", ")))"
        }.joined(separator: "\n")
    }

    public var isEmpty: Bool { rows.allSatisfy { $0.count.total == 0 } }

    /// `notes` are messages from reading the file (fields renamed or ignored);
    /// they're listed first.
    public static func make(_ input: ExportFile, existing: ExistingIDs, notes: [String] = [],
                            makeID: () -> UUID = UUID.init) -> ImportPlan {
        var file = input.withIDs(make: makeID)
        var warnings: [String] = notes

        func ids<T>(_ items: [T]?, _ id: (T) -> UUID?) -> Set<UUID> { Set((items ?? []).compactMap(id)) }
        let categoryIDs = existing.categories.union(ids(file.categories) { $0.id })
        let goalIDs = existing.goals.union(ids(file.goals) { $0.id })
        let taskIDs = existing.tasks.union(ids(file.tasks) { $0.id })

        // Milestones need a goal.
        file.milestones = file.milestones?.filter { milestone in
            guard let goalID = milestone.goalID, goalIDs.contains(goalID) else {
                warnings.append("Milestone “\(milestone.title)” skipped: its goal isn't in the file or the app.")
                return false
            }
            return true
        }
        let milestoneIDs = existing.milestones.union(ids(file.milestones) { $0.id })

        file.goals = file.goals?.map { goal in
            var goal = goal
            if let parent = goal.parentGoalID, !goalIDs.contains(parent) || parent == goal.id {
                goal.parentGoalID = nil
                warnings.append("Goal “\(goal.title)”: parent goal not found, so it's added on its own.")
            }
            if let parent = goal.parentMilestoneID, !milestoneIDs.contains(parent) {
                goal.parentMilestoneID = nil
                warnings.append("Goal “\(goal.title)”: milestone not found, so it's added on its own.")
            }
            if let id = goal.categoryID, !categoryIDs.contains(id) {
                goal.categoryID = nil
                warnings.append("Goal “\(goal.title)”: category not found, so it has none.")
            }
            if let metric = goal.healthMetric, HealthMetric(rawValue: metric) == nil, WorkoutSource(rawValue: metric) == nil {
                goal.healthMetric = nil
                warnings.append("Goal “\(goal.title)”: “\(metric)” isn't a Health metric, so it isn't tracked from Health.")
            }
            return goal
        }
        file.tasks = file.tasks?.map { task in
            var task = task
            if let id = task.categoryID, !categoryIDs.contains(id) {
                task.categoryID = nil
                warnings.append("Task “\(task.title)”: category not found, so it has none.")
            }
            if let id = task.milestoneID, !milestoneIDs.contains(id) {
                task.milestoneID = nil
                warnings.append("Task “\(task.title)”: milestone not found, so it's not linked.")
            }
            if let id = task.goalID, !goalIDs.contains(id) {
                task.goalID = nil
                warnings.append("Task “\(task.title)”: goal not found, so it's not linked.")
            }
            if task.goalID != nil && task.milestoneID != nil { task.goalID = nil }
            return task
        }
        file.progressEntries = file.progressEntries?.filter { entry in
            guard let goalID = entry.goalID, goalIDs.contains(goalID) else {
                warnings.append("A logged value of \(entry.value) skipped: its goal isn't in the file or the app.")
                return false
            }
            return true
        }
        file.timeEntries = file.timeEntries?.filter { entry in
            let ownedByTask: Bool = entry.taskID.map { taskIDs.contains($0) } ?? false
            let ownedByGoal: Bool = entry.goalID.map { goalIDs.contains($0) } ?? false
            let owned = ownedByTask || ownedByGoal
            if !owned { warnings.append("A time entry skipped: its task or goal isn't in the file or the app.") }
            return owned
        }

        var unknownMetrics = Set<String>()
        file.healthSamples = file.healthSamples?.filter { sample in
            if HealthMetric(rawValue: sample.metric) != nil { return true }
            unknownMetrics.insert(sample.metric)
            return false
        }
        for metric in unknownMetrics.sorted() {
            warnings.append("Health values for “\(metric)” skipped: not a metric the app knows (\(HealthMetric.allCases.map(\.rawValue).joined(separator: ", "))).")
        }

        func count<T>(_ items: [T]?, _ known: Set<UUID>, _ id: (T) -> UUID?) -> Count {
            var count = Count()
            for item in items ?? [] {
                if let id = id(item), known.contains(id) { count.updated += 1 } else { count.new += 1 }
            }
            return count
        }
        let rows: [(kind: String, count: Count)] = [
            ("category", count(file.categories, existing.categories) { $0.id }),
            ("goal", count(file.goals, existing.goals) { $0.id }),
            ("milestone", count(file.milestones, existing.milestones) { $0.id }),
            ("task", count(file.tasks, existing.tasks) { $0.id }),
            ("logged value", count(file.progressEntries, existing.progressEntries) { $0.id }),
            ("time entry", count(file.timeEntries, existing.timeEntries) { $0.id }),
            ("note", count(file.notes, existing.notes) { $0.id }),
            ("Health value", count(file.healthSamples, existing.healthSamples) { $0.id }),
            ("workout", count(file.workouts, existing.workouts) { $0.id }),
        ]
        return ImportPlan(file: file, warnings: warnings, rows: rows)
    }

    static func plural(_ kind: String) -> String {
        switch kind {
        case "category": "categories"
        case "time entry": "time entries"
        default: kind + "s"
        }
    }

    private init(file: ExportFile, warnings: [String], rows: [(kind: String, count: Count)]) {
        self.file = file
        self.warnings = warnings
        self.rows = rows
    }
}
