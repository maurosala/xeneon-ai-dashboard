import Foundation

/// Requests that arrived while the user was looking elsewhere (design §2, "Nuove richieste in MANUAL"). Each choice of
/// what to see (a row tap, SHOW MOST URGENT, a return to AUTO) records the requests (P0) on screen at that moment
/// (`seen`): they were in front of the user. A request is unseen when it is P0, not shown, not in that set and began
/// after the launch (the requests already waiting when the dashboard started count as seen, as the first state is
/// not loaded yet at that moment). It stops being unseen when it is shown, when the user chooses again, or when it
/// leaves P0. The set, not the time of the choice, decides: a request that began just before a choice but reached the
/// screen after it is still new.
public struct RequestAttention: Equatable, Sendable {
    public let launchedAt: Date
    /// The requests on screen at the last choice.
    public private(set) var seen: Set<RequestKey>

    public init(launchedAt: Date, seen: Set<RequestKey> = []) {
        self.launchedAt = launchedAt
        self.seen = seen
    }

    /// Records a choice: the requests among `sessions` (the projected ones on screen) are seen, those recorded at the
    /// previous choice are forgotten.
    public mutating func userChose(seeing sessions: [SessionSnapshot], now: Date) {
        seen = Set(Self.requests(in: sessions, now: now).map(RequestKey.init))
    }

    /// Whether unseen requests are flagged at all (design §2, "Nuove richieste in MANUAL"): in MANUAL (a pinned
    /// session, the overview, the statistics), or whenever the detail is not on screen (medium and narrow layouts with
    /// the overlay closed, where the top bar is the only signal left). In AUTO with the detail visible nothing is new:
    /// AUTO is already supervising.
    public static func isActive(mode: DetailMode, isDetailVisible: Bool) -> Bool {
        mode != .follow || !isDetailVisible
    }

    /// `sessions` are the projected ones (`VisibleProjection`), so a hidden provider's request is never unseen.
    /// `shown` is the session on screen now.
    public func unseen(
        in sessions: [SessionSnapshot], shown: SessionSnapshot.ID?, now: Date
    ) -> Set<SessionSnapshot.ID> {
        Set(
            Self.requests(in: sessions, now: now)
                .filter { $0.id != shown && $0.state.since > launchedAt && !seen.contains(RequestKey($0)) }
                .map(\.id)
        )
    }

    private static func requests(in sessions: [SessionSnapshot], now: Date) -> [SessionSnapshot] {
        sessions.filter { SupervisionPriority.level(of: $0, now: now) == .request }
    }
}
