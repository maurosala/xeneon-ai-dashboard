// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "xeneon-ai-dashboard",
    platforms: [.macOS("27.0")],
    targets: [
        .target(
            name: "DashboardCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "XeneonAIDashboard",
            dependencies: ["DashboardCore"]
        ),
        .executableTarget(
            name: "xeneon-ai-dashboard-hook",
            dependencies: ["DashboardCore"]
        ),
        .testTarget(
            name: "DashboardCoreTests",
            dependencies: ["DashboardCore"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "DashboardAppTests",
            dependencies: ["XeneonAIDashboard", "DashboardCore"]
        ),
    ]
)
