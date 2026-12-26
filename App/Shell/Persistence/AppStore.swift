import Foundation
import ShellCore
import SwiftData

/// Builds the app's single database, shared by every module (PLAN.md §1.2).
enum AppStore {
    /// Every module's model types. Add a new module's types here.
    static var schema: Schema { Schema(versionedSchema: TrackerSchemaV1.self) }

    /// Set when the database on disk couldn't be opened and the app fell back
    /// to a temporary one, so the user is told instead of the app closing.
    @MainActor static var openError: String?

    /// The one container, shared by the app and its Shortcuts actions (which
    /// can run with the app in the background).
    @MainActor private static var shared: ModelContainer?

    @MainActor
    static func sharedContainer(launch: LaunchOptions = LaunchOptions()) -> ModelContainer {
        if let shared { return shared }
        let container = makeContainer(launch: launch)
        shared = container
        return container
    }

    @MainActor
    static func makeContainer(launch: LaunchOptions) -> ModelContainer {
        do {
            if launch.usesThrowawayStore {
                let container = try ModelContainer(
                    for: schema,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                )
                if launch.useDemoData {
                    DemoData.seed(into: container.mainContext)
                }
                return container
            }
            return try ModelContainer(
                for: schema,
                migrationPlan: TrackerMigrationPlan.self,
                configurations: ModelConfiguration(url: storeURL())
            )
        } catch {
            openError = "\(error)"
            do {
                return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch {
                fatalError("Could not open even a temporary database: \(error)")
            }
        }
    }

    /// The App Group container when available, so widgets can read the data
    /// later; otherwise the app's own Application Support folder.
    private static func storeURL() -> URL {
        let fileManager = FileManager.default
        let base = fileManager.containerURL(forSecurityApplicationGroupIdentifier: AppIdentity.appGroupID)
            ?? URL.applicationSupportDirectory
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appending(path: "Utility.store")
    }
}
