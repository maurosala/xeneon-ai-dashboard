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

    /// What two passes stored together.
    public func merged(with other: ArchiveChanges) -> ArchiveChanges {
        ArchiveChanges(
            earliestUsage: [earliestUsage, other.earliestUsage].compactMap { $0 }.min(),
            hasNewLimits: hasNewLimits || other.hasNewLimits
        )
    }

    mutating func recordUsage(_ records: [UsageRecord]) {
        guard let earliest = records.lazy.map(\.timestamp).min() else { return }
        earliestUsage = min(earliestUsage ?? earliest, earliest)
    }
}

/// The outcome of one ingestion pass (`IngestionWorker`): the new events (or why no source could be read), the
/// non-fatal errors and what the pass stored.
struct IngestionPassResult: Sendable {
    let events: Result<[SessionEvent], Error>
    let errors: [String]
    let changes: ArchiveChanges
    let latestHookEvents: [Provider: Date]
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
