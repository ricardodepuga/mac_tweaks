// swift-tools-version:5.9
import PackageDescription

// The Finder extension (Extensions/FinderExtension) is not a SwiftPM target: it has to be
// linked as an app extension, which scripts/build-app.sh does with swiftc.
let package = Package(
    name: "MacTweaks",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "DockLockCore"),
        .target(name: "NewItemCore"),
        .executableTarget(name: "MacTweaks", dependencies: ["DockLockCore", "NewItemCore"]),
        .testTarget(name: "DockLockCoreTests", dependencies: ["DockLockCore"]),
        .testTarget(name: "NewItemCoreTests", dependencies: ["NewItemCore"]),
    ]
)
