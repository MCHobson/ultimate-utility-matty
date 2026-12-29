import Foundation

/// Makes hand-written (or AI-written) files fit the export format before
/// decoding: key names are matched ignoring case ("goalId" → "goalID"),
/// common alternative names are translated ("type" → "horizon",
/// "isCompleted", recurrence "count"), and fields the app can't use are
/// reported instead of silently dropped.
enum FileNormalizer {
    struct Result {
        var data: Data
        var notes: [String]
    }

    /// Field names per item type, as the app writes them.
    static let known: [String: [String]] = [
        "categories": ["id", "name", "colorKey", "order"],
        "goals": ["id", "title", "notes", "horizon", "measurement", "targetValue", "startValue", "unit",
                  "frequencyPeriod", "startDate", "dueDate", "status", "createdAt", "parentGoalID", "parentMilestoneID",
                  "categoryID", "milestoneGrace", "healthMetric", "workoutFilter"],
        "milestones": ["id", "goalID", "title", "notes", "dueDate", "completedAt", "autoComplete", "weight", "order", "checkpointValue"],
        "tasks": ["id", "title", "notes", "priority", "dueDate", "hasDueTime", "dueIsWeek", "reminderOffsetMinutes",
                  "completedAt", "createdAt", "categoryID", "goalID", "milestoneID", "subtasks", "recurrence",
                  "completions", "pauses", "workoutFilter", "workoutsSince"],
        "subtasks": ["id", "title", "isDone"],
        "recurrence": ["frequency", "interval", "weekdays", "dayOfMonth", "mode", "timesPerPeriod", "endDate", "anchor"],
        "completions": ["id", "occurrenceDate", "completedAt", "workoutKey"],
        "pauses": ["id", "start", "end"],
        "progressEntries": ["id", "goalID", "date", "value", "note"],
        "timeEntries": ["id", "start", "end", "note", "taskID", "goalID"],
        "notes": ["id", "text", "richText", "createdAt", "updatedAt", "pinnedAt"],
        "healthSamples": ["id", "metric", "date", "value"],
        "workouts": ["id", "type", "start", "minutes", "distanceKm", "calories"],
        "": ["format", "version", "exportedAt", "categories", "goals", "milestones", "tasks", "progressEntries",
             "timeEntries", "notes", "healthSamples", "workouts"],
    ]

    /// Other names people use for a field, per item type.
    static let aliases: [String: [String: String]] = [
        "": ["entries": "progressEntries", "loggedValues": "progressEntries", "values": "progressEntries",
             "time": "timeEntries", "health": "healthSamples", "healthData": "healthSamples"],
        "categories": ["title": "name", "color": "colorKey"],
        "goals": ["type": "horizon", "term": "horizon", "name": "title", "description": "notes",
                  "parentID": "parentGoalID", "due": "dueDate", "deadline": "dueDate", "target": "targetValue",
                  "start": "startValue", "category": "categoryID", "grace": "milestoneGrace",
                  "metric": "healthMetric"],
        "milestones": ["name": "title", "description": "notes", "due": "dueDate", "deadline": "dueDate", "target": "checkpointValue",
                       "value": "checkpointValue"],
        "tasks": ["name": "title", "description": "notes", "due": "dueDate", "deadline": "dueDate",
                  "repeat": "recurrence", "recurring": "recurrence", "checklist": "subtasks", "steps": "subtasks"],
        "subtasks": ["name": "title", "done": "isDone", "isCompleted": "isDone", "completed": "isDone"],
        "recurrence": ["count": "timesPerPeriod", "times": "timesPerPeriod", "timesPerWeek": "timesPerPeriod",
                       "every": "interval", "days": "weekdays", "until": "endDate", "end": "endDate"],
        "progressEntries": ["amount": "value", "notes": "note"],
        "timeEntries": ["notes": "note"],
        "notes": ["body": "text", "content": "text", "title": "text", "pinned": "pinnedAt"],
        "healthSamples": ["type": "metric", "day": "date", "amount": "value"],
        "workouts": ["activity": "type", "name": "type", "startTime": "start", "date": "start", "duration": "minutes",
                     "distance": "distanceKm", "energy": "calories"],
    ]

    /// Fields meaning "this is done" that become a completion date.
    static let doneFlags: Set<String> = ["iscompleted", "completed", "isdone", "done"]

    static func normalize(_ data: Data, now: Date) -> Result {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return Result(data: data, notes: [])
        }
        var notes = Notes()
        let stamp = isoString(now)
        let fixed = fixRecord(root, type: "", notes: &notes, now: stamp)
        guard let out = try? JSONSerialization.data(withJSONObject: fixed) else { return Result(data: data, notes: []) }
        return Result(data: out, notes: notes.lines)
    }

    private static func fixRecord(_ record: [String: Any], type: String, notes: inout Notes, now: String) -> [String: Any] {
        let names = known[type] ?? []
        let byLowercase = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let typeAliases = Dictionary((aliases[type] ?? [:]).map { ($0.key.lowercased(), $0.value) },
                                     uniquingKeysWith: { a, _ in a })
        var out: [String: Any] = [:]
        var doneFlag: Bool?
        for (key, value) in record {
            let lower = key.lowercased()
            if let name = byLowercase[lower] {
                if name != key { notes.renamed(key, to: name, in: type) }
                if out[name] == nil || name == key { out[name] = value }
            } else if let name = typeAliases[lower] {
                notes.renamed(key, to: name, in: type)
                if out[name] == nil, record[name] == nil { out[name] = value }
            } else if type != "" && type != "subtasks" && doneFlags.contains(lower) {
                doneFlag = (value as? Bool) ?? ((value as? NSNumber)?.boolValue ?? false)
                notes.renamed(key, to: "completedAt", in: type)
            } else {
                notes.ignored(key, in: type)
            }
        }

        // Values that need translating.
        if type == "goals", let horizon = out["horizon"] as? String {
            let squashed = horizon.lowercased().filter(\.isLetter)
            if squashed.hasPrefix("short") { out["horizon"] = "shortTerm" }
            else if squashed.hasPrefix("long") { out["horizon"] = "longTerm" }
        }
        if type == "recurrence" {
            if let frequency = out["frequency"] as? String {
                let lower = frequency.lowercased()
                out["frequency"] = ["day": "daily", "week": "weekly", "month": "monthly"][lower] ?? lower
            }
            if out["timesPerPeriod"] != nil, out["mode"] == nil { out["mode"] = "timesPerPeriod" }
        }
        if type == "notes", let pinned = out["pinnedAt"] as? Bool {
            if pinned { out["pinnedAt"] = now } else { out["pinnedAt"] = nil }
        }
        if doneFlag == true, out["completedAt"] == nil { out["completedAt"] = now }

        // Children.
        for (key, value) in out {
            let childType = (key == "recurrence") ? "recurrence" : key
            if let list = value as? [Any], known[childType] != nil, childType != "" {
                out[key] = list.map { item in
                    (item as? [String: Any]).map { fixRecord($0, type: childType, notes: &notes, now: now) } ?? item
                }
            } else if let child = value as? [String: Any], key == "recurrence" {
                out[key] = fixRecord(child, type: "recurrence", notes: &notes, now: now)
            }
        }
        return out
    }

    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    /// Collects one line per distinct ignored field (renames are recorded
    /// but not shown: the preview's counts already reflect them).
    struct Notes {
        private var renames: [String: Set<String>] = [:]   // "goals.type → horizon" grouped
        private var ignoredFields: [String: Int] = [:]
        private var order: [String] = []

        mutating func renamed(_ from: String, to name: String, in type: String) {
            let key = "\(label(type)): “\(from)” read as “\(name)”"
            if renames[key] == nil { renames[key] = []; order.append(key) }
        }

        mutating func ignored(_ field: String, in type: String) {
            let key = "\(label(type)): “\(field)”"
            if ignoredFields[key] == nil { order.append("ignored:" + key) }
            ignoredFields[key, default: 0] += 1
        }

        var lines: [String] {
            var ignored: [String] = []
            for key in order {
                if key.hasPrefix("ignored:") {
                    let field = String(key.dropFirst("ignored:".count))
                    let reason = FileNormalizer.unsupported[field] ?? "not something the app stores"
                    ignored.append("Ignored \(field) — \(reason).")
                }
            }
            return ignored
        }

        private func label(_ type: String) -> String {
            switch type {
            case "": "File"
            case "progressEntries": "Logged values"
            case "timeEntries": "Time entries"
            default: type.prefix(1).uppercased() + type.dropFirst()
            }
        }
    }

    /// Plain reasons for fields people often include that have no place.
    static let unsupported: [String: String] = [:]
}
