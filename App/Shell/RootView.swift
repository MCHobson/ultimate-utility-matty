import ShellCore
import SwiftUI

struct RootView: View {
    let launch: LaunchOptions
    private let registry = AppModules.registry

    var body: some View {
        if registry.showsHub {
            HubView(registry: registry, launch: launch)
        } else {
            AppModules.rootView(for: registry.primary, launch: launch)
        }
    }
}

/// Switcher between utilities. Only shown once a second module exists
/// (PLAN.md §1.2); its real design is decided then.
private struct HubView: View {
    let registry: ModuleRegistry
    let launch: LaunchOptions

    var body: some View {
        NavigationStack {
            List(registry.modules) { module in
                NavigationLink {
                    AppModules.rootView(for: module, launch: launch)
                } label: {
                    Label(module.displayName, systemImage: module.systemImage)
                }
            }
            .navigationTitle("Utility")
        }
    }
}
