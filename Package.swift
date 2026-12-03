// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskState",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DeskState", targets: ["DeskState"]),
    ],
    targets: [
        // Pure logic with no AppKit / Accessibility dependencies, so it can be unit tested.
        .target(name: "DeskStateCore"),
        // The menu bar app: Accessibility, AppleScript, hotkeys, triggers, UI.
        .executableTarget(
            name: "DeskState",
            dependencies: ["DeskStateCore"]
        ),
        .testTarget(
            name: "DeskStateCoreTests",
            dependencies: ["DeskStateCore"]
        ),
    ]
)
