import Foundation
import Testing
@testable import ShellCore

@Suite struct ModuleRegistryTests {
    let tracker = ModuleDescriptor(id: "tracker", displayName: "Tracker", systemImage: "checklist")
    let notes = ModuleDescriptor(id: "notes", displayName: "Ideas", systemImage: "lightbulb")

    @Test func singleModuleOpensDirectlyWithoutHub() throws {
        let registry = try ModuleRegistry([tracker])
        #expect(registry.showsHub == false)
        #expect(registry.primary == tracker)
    }

    @Test func twoModulesShowHub() throws {
        let registry = try ModuleRegistry([tracker, notes])
        #expect(registry.showsHub)
        #expect(registry.module(id: "notes") == notes)
        #expect(registry.module(id: "salary") == nil)
    }

    @Test func rejectsEmptyAndDuplicates() {
        #expect(throws: ModuleRegistry.Error.empty) { try ModuleRegistry([]) }
        #expect(throws: ModuleRegistry.Error.duplicateID("tracker")) {
            try ModuleRegistry([tracker, tracker])
        }
    }
}

@Suite struct LaunchOptionsTests {
    @Test func defaultsWhenNoArguments() {
        #expect(LaunchOptions(arguments: ["/path/Utility"]) == LaunchOptions())
    }

    @Test func parsesScreenAppearanceAndDemoData() {
        let options = LaunchOptions(arguments: ["Utility", "-screen", "Goals", "-appearance", "dark", "-demoData"])
        #expect(options.screen == "goals")
        #expect(options.appearance == .dark)
        #expect(options.useDemoData)
    }

    @Test func throwawayStoreFlags() {
        #expect(LaunchOptions(arguments: ["-inMemory"]).usesThrowawayStore)
        #expect(LaunchOptions(arguments: ["-demoData"]).usesThrowawayStore)
        #expect(!LaunchOptions(arguments: []).usesThrowawayStore)
    }

    @Test func ignoresUnknownAppearanceAndMissingValues() {
        #expect(LaunchOptions(arguments: ["-appearance", "sepia"]).appearance == .system)
        #expect(LaunchOptions(arguments: ["-screen"]).screen == nil)
    }
}

@Suite struct AppGroupHeartbeatTests {
    @Test func roundTripsLastOpen() throws {
        let suite = "test.heartbeat.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let heartbeat = AppGroupHeartbeat(defaults: defaults)
        #expect(heartbeat.lastAppOpen == nil)

        let opened = Date(timeIntervalSince1970: 1_800_000_000)
        heartbeat.recordAppOpen(at: opened)
        #expect(heartbeat.lastAppOpen == opened)
    }
}
