// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "EdgeDashboard",
    platforms: [.macOS("27.0")],
    targets: [
        .target(
            name: "DashboardCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "EdgeDashboard",
            dependencies: ["DashboardCore"]
        ),
        .executableTarget(
            name: "edge-dashboard-hook",
            dependencies: ["DashboardCore"]
        ),
        .testTarget(
            name: "DashboardCoreTests",
            dependencies: ["DashboardCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
