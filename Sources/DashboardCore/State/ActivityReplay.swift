import Foundation

/// Rebuilds the Activity Stream at launch from the end of the hook log (design §3, "All'avvio"): ingestion resumes
/// from its saved offset and never reads those lines again, so this is the only history the stream gets.
///
/// - Reads at most `maxBytes` from the end of `hookLog`; when that file is shorter, the rest of the budget comes from
///   the end of `rotated` (`hook-events.jsonl.1`), whose lines come first. A read that starts inside a file drops
///   its first line, which may be cut: lines always start at a line boundary.
/// - Lines are parsed with `HookEventParser` (bad ones are skipped), kept within `recentSessionWindow`
///   (`SessionEventFilter`), ordered by time (stable), and passed to a scratch `SessionStateMachine`: each change,
///   event by event, becomes an `ActivityEvent` at the event's own time, source `.hooks`.
/// - Never throws: a file that cannot be read gives no lines, and the outcome says so (`isHookLogUnreadable`); a
///   missing file is no error (no hook has run yet, or the log was just rotated).
public enum ActivityReplay {
    public struct Outcome: Equatable, Sendable {
        /// Newest first, as `ActivityLog.events`.
        public let events: [ActivityEvent]
        /// The hook log, or its rotated file, exists but could not be read.
        public let isHookLogUnreadable: Bool
        public let latestHookEvents: [Provider: Date]
    }

    public static func replay(
        hookLog: URL, rotated: URL?, now: Date, maxBytes: Int = AppConstants.activityReplayBytes
    ) -> Outcome {
        let current = tail(of: hookLog, maxBytes: maxBytes)
        let older = rotated.map { tail(of: $0, maxBytes: maxBytes - current.bytes) } ?? Tail()
        var latest: [Provider: Date] = [:]
        let parsed = (older.lines + current.lines).compactMap { HookEventParser.parse(line: $0, updating: &latest) }
        let events = SessionEventFilter.recent(parsed, now: now)
            .enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
        return Outcome(events: replay(events), isHookLogUnreadable: current.isUnreadable || older.isUnreadable,
                       latestHookEvents: latest)
    }

    /// `replay(...).events`.
    public static func events(
        hookLog: URL, rotated: URL?, now: Date, maxBytes: Int = AppConstants.activityReplayBytes
    ) -> [ActivityEvent] {
        replay(hookLog: hookLog, rotated: rotated, now: now, maxBytes: maxBytes).events
    }

    private static func replay(_ events: [SessionEvent]) -> [ActivityEvent] {
        var sessions = SessionStateMachine()
        var log = ActivityLog()
        for event in events {
            let key = event.sessionKey
            let before = sessions.snapshot(for: key, at: event.timestamp)
            sessions.apply(event)
            log.record(before: before, after: sessions.snapshot(for: key, at: event.timestamp), at: event.timestamp,
                       source: .hooks)
        }
        return log.events
    }

    /// The complete lines in the last `maxBytes` of a file, and how many bytes it holds within that budget.
    private struct Tail {
        var lines: [String] = []
        var bytes = 0
        var isUnreadable = false
    }

    /// Nothing when there is no budget or no file; flagged unreadable when the file exists but cannot be read.
    private static func tail(of url: URL, maxBytes: Int) -> Tail {
        guard maxBytes > 0, FileManager.default.fileExists(atPath: url.path) else { return Tail() }
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64 else {
            return Tail(isUnreadable: true)
        }
        let budget = UInt64(maxBytes)
        let start = size > budget ? size - budget : 0
        guard let read = try? JSONLTailReader.readNewLines(at: url, from: start, maxBytes: maxBytes) else {
            return Tail(isUnreadable: true)
        }
        let lines = start > 0 ? Array(read.lines.dropFirst()) : read.lines
        return Tail(lines: lines, bytes: Int(min(size, budget)))
    }
}
