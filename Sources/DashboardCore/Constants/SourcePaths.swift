import Foundation

/// Locations of read-only sources and the app data directory. Injectable for tests.
public struct SourcePaths: Sendable {
    public let claudeProjects: URL
    public let codexSessions: URL
    public let dataDir: URL

    public init(claudeProjects: URL, codexSessions: URL, dataDir: URL) {
        self.claudeProjects = claudeProjects
        self.codexSessions = codexSessions
        self.dataDir = dataDir
    }

    public var database: URL { dataDir.appendingPathComponent(AppConstants.databaseFileName) }
    public var hookEvents: URL { dataDir.appendingPathComponent(AppConstants.hookEventsFileName) }
    public var claudeLimits: URL { dataDir.appendingPathComponent(AppConstants.claudeLimitsFileName) }

    public static let standard: SourcePaths = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return SourcePaths(
            claudeProjects: home.appendingPathComponent(".claude/projects", isDirectory: true),
            codexSessions: home.appendingPathComponent(".codex/sessions", isDirectory: true),
            dataDir: home.appendingPathComponent("Library/Application Support/EdgeDashboard", isDirectory: true)
        )
    }()
}
