import Foundation

/// Reads what is new in the sources — Claude Code transcripts, Codex rollouts, `hook-events.jsonl`,
/// `claude-limits.json` — stores usage and limits in `UsageStore`, and returns the new session events.
///
/// - Scope: `ingest(.all)` lists every source file; `ingest(.changed(paths))` reads only the transcripts and
///   rollouts in `paths` (as FSEvents reports them), plus the hook log and the limits file, which every pass reads.
/// - Offsets: kept per file path in the store, loaded once into memory and written through (`OffsetCache`).
///   Files are read in pieces of about `readChunkBytes`; each piece's records (and limits) are stored first and its
///   offset only after. A crash in between re-reads the same lines next time, which the store's upsert makes
///   idempotent. An unchanged file with the same identity and size is not opened.
/// - Errors: a file that cannot be read does not stop the pass; its error is listed in `lastErrors` and the
///   events of its pieces already stored are still returned. A pass throws only when no source could be
///   read at all and at least one failed. Missing source folders/files (no Codex, hook not run yet) are not errors.
/// - Changes: `lastChanges` tells what the last pass stored (earliest usage timestamp, new limits).
/// - Subagents (Ruling R11): transcripts under a `subagents/` folder give usage only, never session events.
/// - Hook log rotation: after a successful read, once more than `hookLogRotationBytes` were consumed, the file is
///   renamed to `hook-events.jsonl.1` (replacing an older one); the renamed file is then drained from the consumed
///   offset to its end — lines the hook appended between the read and the rename — and the offset reset to 0 for the
///   new file, which the hook recreates (it appends with O_APPEND to the path). A failed read never rotates.
///
/// Not thread-safe and deliberately not `Sendable`: it keeps per-file Codex parsers, offsets and the last
/// `claude-limits.json` modification date in memory. Own it from one serial context (an actor or a serial queue).
public final class IngestionService {
    private let paths: SourcePaths
    private let store: UsageStore
    private let hookLogRotationBytes: UInt64
    private let readChunkBytes: Int
    private let changeFilter: SourceChangeFilter
    private var offsets: OffsetCache
    /// One parser per rollout path for the service lifetime: it carries the session id/project of `session_meta`.
    private var codexParsers: [String: CodexRolloutParser] = [:]
    private var claudeLimitsModifiedAt: Date?
    /// What the pass being run stored so far (`commit` adds to it).
    private var changes = ArchiveChanges.none

    /// Test seam: called after the hook log was read and before it is rotated.
    var willRotateHookLog: (() throws -> Void)?

    /// Non-fatal errors of the last pass, one "path: reason" entry per failure.
    public private(set) var lastErrors: [String] = []
    /// What the last pass stored in the archive.
    public private(set) var lastChanges = ArchiveChanges.none
    private(set) var latestHookEvents: [Provider: Date] = [:]

    public init(
        paths: SourcePaths,
        store: UsageStore,
        hookLogRotationBytes: UInt64 = AppConstants.hookLogRotationBytes,
        readChunkBytes: Int = AppConstants.ingestReadChunkBytes
    ) {
        self.paths = paths
        self.store = store
        self.hookLogRotationBytes = hookLogRotationBytes
        self.readChunkBytes = readChunkBytes
        changeFilter = SourceChangeFilter(paths: paths)
        offsets = OffsetCache(store: store)
    }

    /// One incremental pass over every source.
    public func ingestAll() throws -> [SessionEvent] {
        try ingest(.all)
    }

    /// One incremental pass over the sources in `scope`.
    /// - Returns: the new events from hooks, Claude transcript activity and Codex activity, by timestamp (stable).
    /// - Throws: `IngestionError.nothingReadable` when every existing source failed.
    public func ingest(_ scope: IngestionScope) throws -> [SessionEvent] {
        var pass = IngestionPass()
        changes = .none

        if FileManager.default.fileExists(atPath: paths.hookEvents.path) {
            pass.collect(paths.hookEvents) { try ingestHookEvents(into: &$0) }
        }
        if FileManager.default.fileExists(atPath: paths.claudeLimits.path) {
            pass.collect(paths.claudeLimits) { _ in try ingestClaudeLimits() }
        }
        let (transcripts, rollouts, scanErrors) = sourceFiles(in: scope)
        pass.errors += scanErrors
        for file in transcripts { pass.collect(file.url) { try ingestClaudeTranscript(file, into: &$0) } }
        for file in rollouts { pass.collect(file.url) { try ingestCodexRollout(file, into: &$0) } }

        lastErrors = pass.errors
        lastChanges = changes
        // Even a sole source can fail after committing events, e.g. during hook rotation.
        // Return those events now: their offsets preclude delivery on the next pass.
        if pass.readCount == 0 && pass.events.isEmpty && !pass.errors.isEmpty {
            throw IngestionError.nothingReadable(errors: pass.errors)
        }
        return pass.eventsByTimestamp
    }

    // MARK: Files in scope

    private typealias ScopeFiles = (transcripts: [SourceFileScanner.File], rollouts: [SourceFileScanner.File], errors: [String])

    private func sourceFiles(in scope: IngestionScope) -> ScopeFiles {
        switch scope {
        case .all:
            let transcripts = SourceFileScanner.files(under: paths.claudeProjects) {
                $0.pathExtension == AppConstants.jsonlExtension
            }
            let rollouts = SourceFileScanner.files(under: paths.codexSessions) {
                $0.pathExtension == AppConstants.jsonlExtension && $0.lastPathComponent.hasPrefix(AppConstants.codexRolloutPrefix)
            }
            return (transcripts.files, rollouts.files, transcripts.errors + rollouts.errors)
        case .changed(let changedPaths):
            var transcripts: [SourceFileScanner.File] = []
            var rollouts: [SourceFileScanner.File] = []
            var errors: [String] = []
            // Real paths: the same keys the full scan's enumerator produces (it resolves symlinks in the roots).
            for path in Set(changedPaths.map(SourceChangeFilter.realPath)).sorted() {
                let url = URL(fileURLWithPath: path)
                do {
                    switch changeFilter.source(of: path) {
                    case .claudeTranscript: transcripts.append(try SourceFileScanner.File(url: url))
                    case .codexRollout: rollouts.append(try SourceFileScanner.File(url: url))
                    case .dataFile, nil: break
                    }
                } catch let error as POSIXError where error.code == .ENOENT { continue }
                catch { errors.append("\(path): \(ErrorText.short(error))") }
            }
            return (transcripts, rollouts, errors)
        }
    }

    // MARK: Sources

    private func ingestHookEvents(into events: inout [SessionEvent]) throws {
        let url = paths.hookEvents
        try forEachNewChunk(of: SourceFileScanner.File(url: url)) { chunk in
            try commit(records: [], limits: nil, chunk: chunk, for: url)
            events += chunk.lines.compactMap { HookEventParser.parse(line: $0, updating: &latestHookEvents) }
        }
        try rotateHookLogIfNeeded(into: &events)
    }

    private func rotateHookLogIfNeeded(into events: inout [SessionEvent]) throws {
        let url = paths.hookEvents
        let cursor = try offsets.cursor(for: url.path)
        let consumed = cursor.offset
        guard consumed > hookLogRotationBytes else { return }
        try willRotateHookLog?()
        // Wait for a later pass if a producer still has the old file open. The lock only covers the rename:
        // once acquired exclusively, every previous writer has closed the old inode and new writers open the new log.
        let rotated: Bool? = try HookLogLock.withLock(for: url, operation: LOCK_EX | LOCK_NB) {
            // The saved offset only applies to the file we just consumed. Leave a
            // replacement in place for the next ingestion pass, starting at byte zero.
            let current = try SourceFileScanner.File(url: url)
            guard current.identity == cursor.identity, cursor.position(in: current) == consumed else { return false }
            guard rename(url.path, paths.rotatedHookEvents.path) == 0 else {
                throw IntegrationError.fileOperation(operation: AppConstants.renameOperation, path: url.path, code: errno)
            }
            return true
        }
        guard rotated == true else { return }
        // The offset belongs to the renamed file now: it is reset even when draining fails.
        let drained: [String]
        do {
            drained = try linesAppended(to: paths.rotatedHookEvents, after: consumed)
        } catch {
            try offsets.setOffset(0, for: url.path)
            throw error
        }
        // Once renamed, the active log cannot deliver these events again, even if SQLite fails.
        events += drained.compactMap { HookEventParser.parse(line: $0, updating: &latestHookEvents) }
        try offsets.setOffset(0, for: url.path)
    }

    /// Complete lines of `url` after `offset`, read in pieces.
    private func linesAppended(to url: URL, after offset: UInt64) throws -> [String] {
        var lines: [String] = []
        var position = offset
        while true {
            let read = try JSONLTailReader.readNewLines(at: url, from: position, maxBytes: readChunkBytes)
            guard read.newOffset > position else { return lines }
            lines += read.lines
            position = read.newOffset
        }
    }

    /// Re-read only when the modification date changed since the last read by this service.
    private func ingestClaudeLimits() throws {
        let url = paths.claudeLimits
        let modifiedAt = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if let modifiedAt, modifiedAt == claudeLimitsModifiedAt { return }

        let data = try Data(contentsOf: url)
        if let limits = ClaudeLimitsParser.parse(data: data, observedAt: modifiedAt ?? Date()) {
            try store.saveReading(limits)
            changes.hasNewLimits = true
        }
        claudeLimitsModifiedAt = modifiedAt
    }

    private func ingestClaudeTranscript(_ file: SourceFileScanner.File, into events: inout [SessionEvent]) throws {
        let keepsActivity = !file.url.pathComponents.contains(ClaudeTranscriptKeys.subagentsDirectory)
        try forEachNewChunk(of: file) { chunk in
            var records: [UsageRecord] = []
            var activity: [SessionEvent] = []
            for line in chunk.lines {
                for item in ClaudeTranscriptParser.parse(line: line) {
                    switch item {
                    case .usage(let record): records.append(record)
                    case .activity(let event) where keepsActivity: activity.append(event)
                    case .activity: break
                    }
                }
            }
            try commit(records: records, limits: nil, chunk: chunk, for: file.url)
            events += activity
        }
    }

    private func ingestCodexRollout(_ file: SourceFileScanner.File, into events: inout [SessionEvent]) throws {
        let path = file.url.path
        try forEachNewChunk(of: file) { chunk in
            if chunk.previousOffset == 0 { codexParsers[path] = nil }
            var parser = try codexParsers[path] ?? primedCodexParser(for: file.url, previousOffset: chunk.previousOffset)
            var records: [UsageRecord] = []
            var activity: [SessionEvent] = []
            var latestLimits: ProviderLimits?
            for line in chunk.lines {
                for item in parser.parse(line: line) {
                    switch item {
                    case .usage(let record): records.append(record)
                    case .activity(let event): activity.append(event)
                    case .limits(let limits) where limits.observedAt >= (latestLimits?.observedAt ?? .distantPast):
                        latestLimits = limits
                    case .limits: break
                    }
                }
            }
            try commit(records: records, limits: latestLimits, chunk: chunk, for: file.url)
            codexParsers[path] = parser
            events += activity
        }
    }

    /// A file resumed mid-way (offset > 0, no parser in memory) needs its `session_meta` first line again.
    private func primedCodexParser(for url: URL, previousOffset: UInt64) throws -> CodexRolloutParser {
        var parser = CodexRolloutParser()
        if previousOffset > 0, let first = try JSONLTailReader.readFirstLine(at: url) {
            _ = parser.parse(line: first)
        }
        return parser
    }

    // MARK: Offsets

    private struct Chunk {
        let lines: [String]
        let newOffset: UInt64
        let previousOffset: UInt64
        let file: SourceFileScanner.File
    }

    /// Calls `body` with each piece of complete lines added since the stored offset, until none is left.
    /// Avoid opening unchanged files. Recheck the opened descriptor so a rename between
    /// enumeration and open cannot associate the new bytes with the old file's identity.
    private func forEachNewChunk(of file: SourceFileScanner.File, _ body: (Chunk) throws -> Void) throws {
        let url = file.url
        let cursor = try offsets.cursor(for: url.path)
        if cursor.position(in: file) == file.size {
            if cursor.identity != file.identity || cursor.offset != file.size || cursor.modifiedNS != file.modifiedNS {
                try offsets.setOffset(file.size, for: url.path, identity: file.identity, modifiedNS: file.modifiedNS)
            }
            return
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let opened = try SourceFileScanner.File(url: url, descriptor: handle.fileDescriptor)
        var offset = cursor.position(in: opened)
        if offset == 0 && cursor.offset != 0 {
            try offsets.setOffset(0, for: url.path, identity: opened.identity)
        }
        while true {
            // Drains Foundation's autoreleased buffers per piece; otherwise a first run keeps gigabytes alive.
            let newOffset: UInt64? = try autoreleasepool {
                let read = try JSONLTailReader.readNewLines(from: handle, offset: offset, maxBytes: readChunkBytes)
                guard !read.lines.isEmpty || read.newOffset != offset else { return nil }
                try body(Chunk(lines: read.lines, newOffset: read.newOffset, previousOffset: offset, file: opened))
                return read.newOffset
            }
            guard let newOffset else { return }
            offset = newOffset
            if offset >= opened.size { return }
        }
    }

    /// Stores records and limits, then — only then — the new offset.
    private func commit(records: [UsageRecord], limits: ProviderLimits?, chunk: Chunk, for url: URL) throws {
        try store.insert(records)
        changes.recordUsage(records)
        if let limits {
            try store.saveReading(limits)
            changes.hasNewLimits = true
        }
        try offsets.setOffset(chunk.newOffset, for: url.path, identity: chunk.file.identity, modifiedNS: chunk.file.modifiedNS)
    }
}
