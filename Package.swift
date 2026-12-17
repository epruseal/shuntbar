// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Shuntbar",
    // iOS uses a version string: the tools version predates the iOS 27 enum
    // case. The deployment target stays at 27.2 so the 27.2 simulator runs it.
    platforms: [.macOS(.v14), .iOS("27.2")],
    products: [
        .library(name: "ShuntCore", targets: ["ShuntCore"]),
    ],
    targets: [
        // Platform-neutral client for the shunt admin API, shared by the
        // macOS menu bar app and the iOS app.
        .target(name: "ShuntCore"),
        .executableTarget(name: "Shuntbar", dependencies: ["ShuntCore"]),
        .testTarget(name: "ShuntCoreTests", dependencies: ["ShuntCore"]),
        // macOS-only checks for the app target, for example window fitting.
        .testTarget(name: "ShuntbarTests", dependencies: ["Shuntbar"]),
    ]
)
