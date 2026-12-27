// swift-tools-version: 6.0
// Pure-Swift logic shared by the app and widgets. Imports only Foundation,
// so it builds and tests on Linux as well as Apple platforms.
import PackageDescription

let package = Package(
    name: "UtilityKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "ShellCore", targets: ["ShellCore"]),
        .library(name: "TrackerCore", targets: ["TrackerCore"]),
        .library(name: "NotesCore", targets: ["NotesCore"]),
    ],
    targets: [
        .target(name: "ShellCore"),
        .target(name: "TrackerCore", dependencies: ["ShellCore"]),
        .testTarget(name: "ShellCoreTests", dependencies: ["ShellCore"]),
        .target(name: "NotesCore"),
        .testTarget(name: "TrackerCoreTests", dependencies: ["TrackerCore"]),
        .testTarget(name: "NotesCoreTests", dependencies: ["NotesCore"]),
    ]
)
