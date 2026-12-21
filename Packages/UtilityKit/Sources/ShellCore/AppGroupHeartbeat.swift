import Foundation

/// Records when the app was last opened, in the App Group's shared defaults,
/// so the widget can show it. In Phase 0 this proves whether the App Group
/// (shared storage between app and widget) survives sideload re-signing.
public struct AppGroupHeartbeat {
    public static let lastOpenKey = "shell.lastAppOpen"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Shared defaults for the App Group, or nil if the group is unavailable.
    public static func shared() -> AppGroupHeartbeat? {
        UserDefaults(suiteName: AppIdentity.appGroupID).map(AppGroupHeartbeat.init)
    }

    public func recordAppOpen(at date: Date = Date()) {
        defaults.set(date.timeIntervalSince1970, forKey: Self.lastOpenKey)
    }

    public var lastAppOpen: Date? {
        guard defaults.object(forKey: Self.lastOpenKey) != nil else { return nil }
        return Date(timeIntervalSince1970: defaults.double(forKey: Self.lastOpenKey))
    }
}
