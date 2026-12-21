import ShellCore
import SwiftUI
import WidgetKit

@main
struct UtilityApp: App {
    private let launch = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)

    init() {
        AppGroupHeartbeat.shared()?.recordAppOpen()
        WidgetCenter.shared.reloadAllTimelines()
    }

    var body: some Scene {
        WindowGroup {
            RootView(launch: launch)
                .preferredColorScheme(launch.appearance.colorScheme)
        }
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
