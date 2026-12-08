import Foundation

/// Keeps only the events that can still matter for the live session list.
public enum SessionEventFilter {
    /// Drops events older than `now − recentSessionWindow`. The first import returns the whole history
    /// (~140k events); replaying it would only resurrect long-dead sessions (permission requests never expire).
    public static func recent(_ events: [SessionEvent], now: Date) -> [SessionEvent] {
        let cutoff = now.addingTimeInterval(-AppConstants.recentSessionWindow)
        return events.filter { $0.timestamp >= cutoff }
    }
}
