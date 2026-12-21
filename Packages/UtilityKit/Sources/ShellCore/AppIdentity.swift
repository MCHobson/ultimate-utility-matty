import Foundation

/// Fixed identifiers for the app. Display names can change freely; the bundle
/// and App Group identifiers must be settled before TestFlight / iCloud setup.
public enum AppIdentity {
    public static let displayName = "Utility"
    public static let bundleID = "com.mchobson.utility"
    public static let widgetBundleID = "com.mchobson.utility.widgets"
    /// Shared container used by the app and its widgets.
    public static let appGroupID = "group.com.mchobson.utility"
}
