import CoreServices
import Foundation
import DashboardCore

/// Watches source folders with FSEvents and calls `onChange` with the files ingestion reads that have changed.
///
/// - Only folders that exist are watched; `restartIfRootsChanged()` picks up folders created later.
/// - Coalescing: the first relevant event schedules `onChange` after `debounce`; events arriving meanwhile join
///   that same call (their paths are united). Latency is therefore bounded by `debounce` even while a session
///   writes continuously.
/// - Scope: `.changed(paths)` normally; `.all` when FSEvents asks for a rescan (dropped events, root changed).
@MainActor
final class FileWatcher {
    nonisolated private static let rescanFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
            | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged
    )
    nonisolated private static let streamFlags = FSEventStreamCreateFlags(
        kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot
    )

    private let roots: [URL]
    private let filter: SourceChangeFilter
    private let debounce: TimeInterval
    private let onChange: @MainActor (IngestionScope) -> Void
    private var stream: FSEventStreamRef?
    private var watchedRoots: [String] = []
    private var pendingChange: Task<Void, Never>?
    private var pendingScope: IngestionScope?

    init(roots: [URL], filter: SourceChangeFilter, debounce: TimeInterval, onChange: @escaping @MainActor (IngestionScope) -> Void) {
        self.roots = roots
        self.filter = filter
        self.debounce = debounce
        self.onChange = onChange
    }

    isolated deinit {
        stop()
    }

    func start() {
        stop()
        watchedRoots = existingRoots()
        guard !watchedRoots.isEmpty else { return }
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let changed = (unsafeBitCast(paths, to: NSArray.self) as? [String]) ?? []
            let needsRescan = (0..<count).contains { flags[$0] & FileWatcher.rescanFlags != 0 }
            // The stream is scheduled on the main queue.
            MainActor.assumeIsolated { watcher.handle(changed, needsRescan: needsRescan) }
        }
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault, callback, &context, watchedRoots as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), ShellSettings.fileEventLatency, Self.streamFlags
        ) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        pendingChange?.cancel()
        pendingChange = nil
        pendingScope = nil
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    /// Restarts the stream when a watched folder appeared or disappeared since `start()`.
    func restartIfRootsChanged() {
        if existingRoots() != watchedRoots { start() }
    }

    private func existingRoots() -> [String] {
        roots.map(\.path)
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map(SourceChangeFilter.realPath)
    }

    private func handle(_ paths: [String], needsRescan: Bool) {
        let relevant = Set(paths.filter(filter.isRelevant))
        guard needsRescan || !relevant.isEmpty else { return }
        let scope: IngestionScope = needsRescan ? .all : .changed(relevant)
        pendingScope = pendingScope?.merged(with: scope) ?? scope
        guard pendingChange == nil else { return }
        pendingChange = Task { [weak self, debounce] in
            try? await Task.sleep(for: .seconds(debounce))
            guard !Task.isCancelled, let self, let scope = pendingScope else { return }
            pendingChange = nil
            pendingScope = nil
            onChange(scope)
        }
    }
}
