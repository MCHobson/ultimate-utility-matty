import ShellCore
import SwiftUI

struct RootView: View {
    let launch: LaunchOptions
    private let registry = AppModules.registry
    @State private var storeError = AppStore.openError

    var body: some View {
        Group {
            if registry.showsHub {
                HubView(registry: registry, launch: launch)
            } else {
                AppModules.rootView(for: registry.primary, launch: launch)
            }
        }
        .alert("Your data couldn't be opened", isPresented: Binding(
            get: { storeError != nil }, set: { if !$0 { storeError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The app is using a temporary, empty database for now, and changes won't be kept. Details: \(storeError ?? "")")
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
