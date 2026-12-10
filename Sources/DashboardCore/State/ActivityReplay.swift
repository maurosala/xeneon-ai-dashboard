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
/// - Never throws: a file that cannot be read gives no lines.
public enum ActivityReplay {
    public static func events(
        hookLog: URL, rotated: URL?, now: Date, maxBytes: Int = AppConstants.activityReplayBytes
    ) -> [ActivityEvent] {
        let current = tail(of: hookLog, maxBytes: maxBytes)
        let older = rotated.map { tail(of: $0, maxBytes: maxBytes - current.bytes).lines } ?? []
        let parsed = (older + current.lines).compactMap(HookEventParser.parse(line:))
        let events = SessionEventFilter.recent(parsed, now: now)
            .enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
        return replay(events)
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

    /// The complete lines in the last `maxBytes` of `url` (none when there is no budget or the file cannot be read),
    /// and how many bytes the file holds within that budget.
    private static func tail(of url: URL, maxBytes: Int) -> (lines: [String], bytes: Int) {
        guard maxBytes > 0,
              let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64
        else { return ([], 0) }
        let budget = UInt64(maxBytes)
        let start = size > budget ? size - budget : 0
        guard let read = try? JSONLTailReader.readNewLines(at: url, from: start, maxBytes: maxBytes) else { return ([], 0) }
        let lines = start > 0 ? Array(read.lines.dropFirst()) : read.lines
        return (lines, Int(min(size, budget)))
    }
}
