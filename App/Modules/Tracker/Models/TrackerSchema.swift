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
        [TaskItem.self, Subtask.self, TaskCategory.self]
    }

    @Model
    final class TaskItem {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        /// `Priority.rawValue` from TrackerCore.
        var priorityRaw: Int = 0
        var dueDate: Date?
        var hasDueTime: Bool = false
        var completedAt: Date?
        var createdAt: Date = Date()
        var category: TaskCategory?
        @Relationship(deleteRule: .cascade, inverse: \Subtask.task)
        var subtasks: [Subtask]? = []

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
        var name: String = ""
        /// A `CategoryPalette` key from TrackerCore.
        var colorKey: String = "slate"
        var order: Int = 0
        @Relationship(deleteRule: .nullify, inverse: \TaskItem.category)
        var tasks: [TaskItem]? = []

        init(name: String, colorKey: String, order: Int) {
            self.name = name
            self.colorKey = colorKey
            self.order = order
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
