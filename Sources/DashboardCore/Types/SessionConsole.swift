/// The state a session row and the detail name, always as text as well as colour (Global Constraints): `Al lavoro`,
/// `Attende risposta`, `Attende autorizzazione`, `Risposta pronta`, `Inattiva`, `Errore`, `Stato non aggiornato`.
public enum SessionStatusKind: Equatable, Sendable, CaseIterable {
    case working
    case awaitingAnswer
    case awaitingApproval
    case ready
    case idle
    case failed
    case unknown
}

/// How long a session has been in its state. `observedWaiting`: it was already waiting when first seen, so the
/// duration counts from then ("rilevata in attesa da…"), not from the start of the wait.
public enum TimeInState: Equatable, Sendable {
    case inState(String)
    case observedWaiting(String)
}

/// The sessions zone's rows in display order (spec: requests, then ready answers, then work in progress, then the
/// collapsible "Inattive e concluse" group). Each group is ordered by `SessionSnapshot.isOrderedBefore`.
public struct SessionGroups: Equatable, Sendable {
    /// Blocked on the user (`Attende risposta` / `Attende autorizzazione`), oldest first.
    public let requests: [SessionSnapshot]
    public let ready: [SessionSnapshot]
    public let working: [SessionSnapshot]
    /// Idle, failed and unknown sessions, and every session whose process ended ("processo terminato").
    public let inactive: [SessionSnapshot]

    public init(requests: [SessionSnapshot], ready: [SessionSnapshot], working: [SessionSnapshot], inactive: [SessionSnapshot]) {
        self.requests = requests
        self.ready = ready
        self.working = working
        self.inactive = inactive
    }
}

/// What the detail panel's header offers.
public enum DetailHeader: Equatable, Sendable {
    /// Follow mode: "In evidenza: segue la richiesta più urgente".
    case following
    /// A pinned session or the pinned statistics: the "Segui automaticamente" button.
    case pinned
    /// No provider visible: the panel shows only its empty state.
    case hidden
}
