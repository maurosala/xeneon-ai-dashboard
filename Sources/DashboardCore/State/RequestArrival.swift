import Foundation

/// When a request row gets its one-shot arrival glow.
public enum RequestArrival {
    /// A row that appears glows only for a request that began within `HUDTiming.arrivalWindow` of `now`: a row
    /// re-created by a layout change, or a request already old at launch, stays quiet.
    public static func isFresh(_ session: SessionSnapshot, now: Date) -> Bool {
        guard session.state.statusKind.isRequest else { return false }
        return now.timeIntervalSince(session.state.since) <= HUDTiming.arrivalWindow
    }

    /// A row already on screen glows when it becomes a request (from any other state).
    public static func didArrive(from old: SessionStatusKind, to new: SessionStatusKind) -> Bool {
        new.isRequest && !old.isRequest
    }
}
