import Foundation

/// What one ingestion pass stored in the archive, so cached figures are recomputed only when needed.
public struct ArchiveChanges: Equatable, Sendable {
    /// Earliest timestamp among the usage records stored by the pass; nil when none were stored.
    public var earliestUsage: Date?
    /// The pass stored provider limits.
    public var hasNewLimits: Bool

    public init(earliestUsage: Date? = nil, hasNewLimits: Bool = false) {
        self.earliestUsage = earliestUsage
        self.hasNewLimits = hasNewLimits
    }

    public static let none = ArchiveChanges()

    public var hasNewUsage: Bool { earliestUsage != nil }

    mutating func recordUsage(_ records: [UsageRecord]) {
        guard let earliest = records.lazy.map(\.timestamp).min() else { return }
        earliestUsage = min(earliestUsage ?? earliest, earliest)
    }
}

/// Which files one ingestion pass reads.
public enum IngestionScope: Equatable, Sendable {
    /// Every source file (first run, safety net, manual refresh).
    case all
    /// Only these changed files (paths as FSEvents reports them), plus the hook log and the limits file.
    case changed(Set<String>)

    /// One pass covering both: `.all` absorbs everything, changed paths are united.
    public func merged(with other: IngestionScope) -> IngestionScope {
        switch (self, other) {
        case (.changed(let mine), .changed(let theirs)): .changed(mine.union(theirs))
        default: .all
        }
    }
}
