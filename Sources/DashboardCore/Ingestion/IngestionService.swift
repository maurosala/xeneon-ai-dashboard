import Foundation

/// Reads what is new in every source — Claude Code transcripts, Codex rollouts, `hook-events.jsonl`,
/// `claude-limits.json` — stores usage and limits in `UsageStore`, and returns the new session events.
///
/// - Offsets: kept per file path in the store. Files are read in pieces of about `readChunkBytes`; each piece's
///   records (and limits) are stored first and its offset only after. A crash in between re-reads the same lines
///   next time, which the store's upsert makes idempotent. A file whose size equals its offset is not opened.
/// - Errors: a file that cannot be read does not stop the pass; its error is listed in `lastErrors` and the
///   events of its pieces already stored are still returned. `ingestAll()` throws only when no source could be
///   read at all and at least one failed. Missing source folders/files (no Codex, hook not run yet) are not errors.
/// - Hook log rotation: once more than `hookLogRotationBytes` of `hook-events.jsonl` were consumed, the file is
///   renamed to `hook-events.jsonl.1` (replacing an older one) and its offset reset to 0; the hook appends with
///   O_APPEND to the path and recreates it. Lines appended between the last read and the rename end up in `.1`
///   and are never read: accepted (at worst one stale session state, corrected by the next event).
///
/// Not thread-safe and deliberately not `Sendable`: it keeps per-file Codex parsers and the last
/// `claude-limits.json` modification date in memory. Own it from one serial context (an actor or a serial queue).
public final class IngestionService {
    private let paths: SourcePaths
    private let store: UsageStore
    private let hookLogRotationBytes: UInt64
    private let readChunkBytes: Int
    /// One parser per rollout path for the service lifetime: it carries the session id/project of `session_meta`.
    private var codexParsers: [String: CodexRolloutParser] = [:]
    private var claudeLimitsModifiedAt: Date?

    /// Non-fatal errors of the last `ingestAll()` pass, one "path: reason" entry per failure.
    public private(set) var lastErrors: [String] = []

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
    }

    /// One incremental pass over all sources.
    /// - Returns: the new events from hooks, Claude transcript activity and Codex activity, by timestamp (stable).
    /// - Throws: `IngestionError.nothingReadable` when every existing source failed.
    public func ingestAll() throws -> [SessionEvent] {
        var pass = IngestionPass()
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: paths.hookEvents.path) {
            pass.collect(paths.hookEvents) { try ingestHookEvents(into: &$0) }
            pass.attempt(paths.hookEvents) { try rotateHookLogIfNeeded() }
        }
        if fileManager.fileExists(atPath: paths.claudeLimits.path) {
            pass.collect(paths.claudeLimits) { _ in try ingestClaudeLimits() }
        }

        let transcripts = SourceFileScanner.files(under: paths.claudeProjects) {
            $0.pathExtension == AppConstants.jsonlExtension
        }
        let rollouts = SourceFileScanner.files(under: paths.codexSessions) {
            $0.pathExtension == AppConstants.jsonlExtension && $0.lastPathComponent.hasPrefix(AppConstants.codexRolloutPrefix)
        }
        pass.errors += transcripts.errors + rollouts.errors
        for file in transcripts.files { pass.collect(file.url) { try ingestClaudeTranscript(file, into: &$0) } }
        for file in rollouts.files { pass.collect(file.url) { try ingestCodexRollout(file, into: &$0) } }

        lastErrors = pass.errors
        if pass.readCount == 0 && !pass.errors.isEmpty {
            throw IngestionError.nothingReadable(errors: pass.errors)
        }
        return pass.eventsByTimestamp
    }

    // MARK: Sources

    private func ingestHookEvents(into events: inout [SessionEvent]) throws {
        let url = paths.hookEvents
        try forEachNewChunk(of: url, size: SourceFileScanner.size(of: url)) { chunk in
            try commit(records: [], limits: nil, chunk: chunk, for: url)
            events += chunk.lines.compactMap(HookEventParser.parse)
        }
    }

    private func rotateHookLogIfNeeded() throws {
        let url = paths.hookEvents
        guard try store.offset(for: url.path) > hookLogRotationBytes else { return }
        // rename(2) atomically replaces an existing `.1`.
        guard rename(url.path, paths.rotatedHookEvents.path) == 0 else {
            throw IntegrationError.fileOperation(operation: "rename", path: url.path, code: errno)
        }
        try store.setOffset(0, for: url.path)
    }

    /// Re-read only when the modification date changed since the last read by this service.
    private func ingestClaudeLimits() throws {
        let url = paths.claudeLimits
        let modifiedAt = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if let modifiedAt, modifiedAt == claudeLimitsModifiedAt { return }

        let data = try Data(contentsOf: url)
        if let limits = ClaudeLimitsParser.parse(data: data, observedAt: modifiedAt ?? Date()) {
            try store.saveLimits(limits)
        }
        claudeLimitsModifiedAt = modifiedAt
    }

    private func ingestClaudeTranscript(_ file: SourceFileScanner.File, into events: inout [SessionEvent]) throws {
        try forEachNewChunk(of: file.url, size: file.size) { chunk in
            var records: [UsageRecord] = []
            var activity: [SessionEvent] = []
            for line in chunk.lines {
                for item in ClaudeTranscriptParser.parse(line: line) {
                    switch item {
                    case .usage(let record): records.append(record)
                    case .activity(let event): activity.append(event)
                    }
                }
            }
            try commit(records: records, limits: nil, chunk: chunk, for: file.url)
            events += activity
        }
    }

    private func ingestCodexRollout(_ file: SourceFileScanner.File, into events: inout [SessionEvent]) throws {
        let path = file.url.path
        try forEachNewChunk(of: file.url, size: file.size) { chunk in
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
    }

    /// Calls `body` with each piece of complete lines added since the stored offset, until none is left.
    /// Nothing is opened when `size` equals the stored offset. `body` must commit the piece's offset.
    private func forEachNewChunk(of url: URL, size: UInt64?, _ body: (Chunk) throws -> Void) throws {
        var offset = try store.offset(for: url.path)
        if let size, size == offset { return }
        while true {
            // Drains Foundation's autoreleased buffers per piece; otherwise a first run keeps gigabytes alive.
            let newOffset: UInt64? = try autoreleasepool {
                let read = try JSONLTailReader.readNewLines(at: url, from: offset, maxBytes: readChunkBytes)
                guard !read.lines.isEmpty || read.newOffset != offset else { return nil }
                try body(Chunk(lines: read.lines, newOffset: read.newOffset, previousOffset: offset))
                return read.newOffset
            }
            guard let newOffset else { return }
            offset = newOffset
            if let size, offset >= size { return }
        }
    }

    /// Stores records and limits, then — only then — the new offset.
    private func commit(records: [UsageRecord], limits: ProviderLimits?, chunk: Chunk, for url: URL) throws {
        try store.insert(records)
        if let limits { try store.saveLimits(limits) }
        try store.setOffset(chunk.newOffset, for: url.path)
    }
}

/// Accumulates the results of one pass: events, non-fatal errors and how many sources were read.
private struct IngestionPass {
    var events: [SessionEvent] = []
    var errors: [String] = []
    var readCount = 0

    /// Runs one source read. Events it appended before failing are kept (their offsets are already stored).
    mutating func collect(_ source: URL, _ read: (inout [SessionEvent]) throws -> Void) {
        do {
            try read(&events)
            readCount += 1
        } catch {
            errors.append("\(source.path): \(ErrorText.short(error))")
        }
    }

    /// Runs a side step (not a read): only its failure is kept.
    mutating func attempt(_ source: URL, _ step: () throws -> Void) {
        do { try step() } catch { errors.append("\(source.path): \(ErrorText.short(error))") }
    }

    var eventsByTimestamp: [SessionEvent] {
        events.enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
    }
}
