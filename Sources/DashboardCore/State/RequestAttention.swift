import Foundation

/// Requests that arrived while the user was looking elsewhere (design §2, "Nuove richieste in MANUAL"). A request is
/// unseen when it is P0 and entered its wait after the user last chose what to see (a row tap, SHOW MOST URGENT, a
/// return to AUTO, the app start): the requests already waiting at that moment were in front of the user. It stops
/// being unseen when it is shown, when the user chooses again, or when it leaves P0.
public struct RequestAttention: Equatable, Sendable {
    public var lastChoiceAt: Date

    public init(lastChoiceAt: Date) {
        self.lastChoiceAt = lastChoiceAt
    }

    public mutating func userChose(at date: Date) {
        lastChoiceAt = date
    }

    /// `sessions` are the projected ones (`VisibleProjection`), so a hidden provider's request is never unseen.
    /// `shown` is the session on screen now.
    public func unseen(
        in sessions: [SessionSnapshot], shown: SessionSnapshot.ID?, now: Date
    ) -> Set<SessionSnapshot.ID> {
        Set(
            sessions
                .filter { $0.id != shown && $0.state.since > lastChoiceAt }
                .filter { SupervisionPriority.level(of: $0, now: now) == .request }
                .map(\.id)
        )
    }
}
