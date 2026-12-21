import Foundation

/// Appearance override, independent of SwiftUI so it can be tested on Linux.
public enum AppearanceOverride: String, Sendable, Equatable {
    case system, light, dark
}

/// Options read from launch arguments. Used by UI tests and CI to open a
/// specific screen with demo data in light or dark mode for screenshots.
///
///     -screen goals -appearance dark -demoData
public struct LaunchOptions: Sendable, Equatable {
    public var screen: String?
    public var appearance: AppearanceOverride
    public var useDemoData: Bool

    public init(screen: String? = nil, appearance: AppearanceOverride = .system, useDemoData: Bool = false) {
        self.screen = screen
        self.appearance = appearance
        self.useDemoData = useDemoData
    }

    public init(arguments: [String]) {
        self.init()
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let argument = arguments[index]
            let next = arguments.index(after: index)
            let value = next < arguments.endIndex ? arguments[next] : nil
            switch argument {
            case "-screen":
                screen = value?.lowercased()
            case "-appearance":
                appearance = value.flatMap { AppearanceOverride(rawValue: $0.lowercased()) } ?? .system
            case "-demoData":
                useDemoData = true
            default:
                break
            }
            index = next
        }
    }
}
