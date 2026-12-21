import ShellCore
import SwiftUI
import TrackerCore

/// Every module the shell hosts, in display order. Add new utilities here.
enum AppModules {
    static let registry: ModuleRegistry = {
        do {
            return try ModuleRegistry([TrackerModule.descriptor])
        } catch {
            fatalError("Invalid module registry: \(error)")
        }
    }()

    @MainActor @ViewBuilder
    static func rootView(for module: ModuleDescriptor, launch: LaunchOptions) -> some View {
        switch module.id {
        case TrackerModule.descriptor.id:
            TrackerRootView(initialTab: TrackerTab(screen: launch.screen))
        default:
            ContentUnavailableView(module.displayName, systemImage: module.systemImage)
        }
    }
}
