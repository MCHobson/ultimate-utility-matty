import Foundation

/// Describes one utility (module) hosted by the app shell, e.g. the Tracker.
public struct ModuleDescriptor: Hashable, Sendable, Identifiable {
    /// Stable identifier. Also used as the module's key in backup files, so
    /// never change it once a module has shipped.
    public let id: String
    public var displayName: String
    /// SF Symbol name for the module's icon.
    public var systemImage: String

    public init(id: String, displayName: String, systemImage: String) {
        self.id = id
        self.displayName = displayName
        self.systemImage = systemImage
    }
}

/// The ordered set of modules the shell hosts.
public struct ModuleRegistry: Sendable {
    public enum Error: Swift.Error, Equatable {
        case empty
        case duplicateID(String)
    }

    public let modules: [ModuleDescriptor]

    public init(_ modules: [ModuleDescriptor]) throws {
        guard !modules.isEmpty else { throw Error.empty }
        var seen = Set<String>()
        for module in modules where !seen.insert(module.id).inserted {
            throw Error.duplicateID(module.id)
        }
        self.modules = modules
    }

    /// With a single module the app opens straight into it. A home hub to
    /// switch between utilities only appears once there are two or more.
    public var showsHub: Bool { modules.count > 1 }

    /// The module the app opens into when there is no hub.
    public var primary: ModuleDescriptor { modules[0] }

    public func module(id: String) -> ModuleDescriptor? {
        modules.first { $0.id == id }
    }
}
