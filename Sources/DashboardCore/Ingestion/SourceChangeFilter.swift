import Foundation

/// Decides whether a changed file reported by FSEvents is one that ingestion reads, and which source it belongs to.
/// The app's own database (in the data directory) is ignored, so writing it never triggers another refresh.
public struct SourceChangeFilter: Sendable {
    public enum Source: Equatable, Sendable {
        case claudeTranscript
        case codexRollout
        /// `hook-events.jsonl` or `claude-limits.json`: always read by every pass.
        case dataFile
    }

    private let claudeRoots: [String]
    private let codexRoots: [String]
    private let dataFiles: Set<String>

    public init(paths: SourcePaths) {
        claudeRoots = Self.variants(of: paths.claudeProjects.path).map(Self.directoryPrefix)
        codexRoots = Self.variants(of: paths.codexSessions.path).map(Self.directoryPrefix)
        dataFiles = Set([paths.hookEvents, paths.claudeLimits].flatMap { Self.variants(of: $0.path) })
    }

    public func isRelevant(_ path: String) -> Bool {
        source(of: path) != nil
    }

    /// The source `path` belongs to, or nil when ingestion does not read it.
    public func source(of path: String) -> Source? {
        if dataFiles.contains(path) { return .dataFile }
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension == AppConstants.jsonlExtension else { return nil }
        if claudeRoots.contains(where: path.hasPrefix) { return .claudeTranscript }
        let isRollout = codexRoots.contains(where: path.hasPrefix) && url.lastPathComponent.hasPrefix(AppConstants.codexRolloutPrefix)
        return isRollout ? .codexRollout : nil
    }

    /// The path with symlinks resolved (FSEvents reports real paths, e.g. `/private/var/…`); unchanged if it cannot be.
    /// A missing file is resolved through its parent directory.
    public static func realPath(_ path: String) -> String {
        if let resolved = realpath(path, nil) {
            defer { free(resolved) }
            return String(cString: resolved)
        }
        let url = URL(fileURLWithPath: path)
        let parent = url.deletingLastPathComponent().path
        guard parent != path, let resolvedParent = realpath(parent, nil) else { return path }
        defer { free(resolvedParent) }
        return URL(fileURLWithPath: String(cString: resolvedParent)).appendingPathComponent(url.lastPathComponent).path
    }

    private static func variants(of path: String) -> [String] {
        Array(Set([path, realPath(path)]))
    }

    private static func directoryPrefix(_ path: String) -> String {
        path.hasSuffix("/") ? path : path + "/"
    }
}
