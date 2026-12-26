import ShellCore
import SwiftData
import SwiftUI
import WidgetKit

@main
struct UtilityApp: App {
    private let launch: LaunchOptions
    private let container: ModelContainer

    init() {
        let launch = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        self.launch = launch
        let container = AppStore.sharedContainer(launch: launch)
        self.container = container
        NotificationService.shared.configure(container: container, enabled: !launch.usesThrowawayStore)
        AppGroupHeartbeat.shared()?.recordAppOpen()
        WidgetCenter.shared.reloadAllTimelines()
    }

    var body: some Scene {
        WindowGroup {
            RootView(launch: launch)
                .preferredColorScheme(launch.appearance.colorScheme)
        }
        .modelContainer(container)
    }
}

extension AppearanceOverride {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
