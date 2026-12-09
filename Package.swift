// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskState",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DeskState", targets: ["DeskState"]),
    ],
    dependencies: [
        // In-app updates from the appcast on the website, signed with an EdDSA key.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        // Pure logic with no AppKit / Accessibility dependencies, so it can be unit tested.
        .target(name: "DeskStateCore"),
        // The menu bar app: Accessibility, AppleScript, hotkeys, triggers, UI.
        .executableTarget(
            name: "DeskState",
            dependencies: [
                "DeskStateCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [
                // Sparkle.framework is copied into Contents/Frameworks by scripts/build-app.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(
            name: "DeskStateCoreTests",
            dependencies: ["DeskStateCore"]
        ),
    ]
)
