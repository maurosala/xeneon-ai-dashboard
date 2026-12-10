import Foundation

/// Supervision priority, P0 (most urgent) to P5. The same classification orders the session groups and feeds AUTO.
public enum PriorityLevel: Int, Comparable, Sendable {
    case request = 0, error, ready, working, inactive, ended

    public static func < (lhs: PriorityLevel, rhs: PriorityLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    /// P0-P3: the levels AUTO may choose from. P4 and P5 are never chosen.
    var isSelectable: Bool { self <= .working }
}

/// Pure rules deciding which session deserves the detail panel (design §1).
public enum SupervisionPriority {
    public static func level(of session: SessionSnapshot, now: Date) -> PriorityLevel {
        if session.hasEndedProcess { return .ended }
        let age = now.timeIntervalSince(session.state.since)
        switch session.state {
        case .waiting: return .request
        case .failed: return age < AppConstants.readyPriorityWindow ? .error : .inactive
        case .ready: return age < AppConstants.readyPriorityWindow ? .ready : .inactive
        case .working: return .working
        case .idle, .unknown: return .inactive
        }
    }

    /// The session AUTO shows: the best non-empty level among P0-P3. P0 is always the oldest request. Within P1-P3
    /// the shown session stays when it is still in that level; otherwise P1 takes the oldest, P2 and P3 the most
    /// recent. Ties go to the smaller id. A change of `lastAction` never changes the result.
    public static func candidate(in sessions: [SessionSnapshot], shown: SessionSnapshot.ID?, now: Date) -> SessionSnapshot? {
        let levelled = sessions.map { ($0, level(of: $0, now: now)) }.filter { $0.1.isSelectable }
        guard let best = levelled.map(\.1).min() else { return nil }
        let inLevel = levelled.filter { $0.1 == best }.map(\.0)
        if best != .request, let shown, let current = inLevel.first(where: { $0.id == shown }) { return current }
        return inLevel.min { isPreferred($0, over: $1, level: best) }
    }

    /// The session "show most urgent" jumps to: the oldest request, else the oldest error, else the best candidate.
    public static func mostUrgent(in sessions: [SessionSnapshot], now: Date) -> SessionSnapshot? {
        for urgent in [PriorityLevel.request, .error] {
            let matches = sessions.filter { level(of: $0, now: now) == urgent }
            if let first = matches.min(by: { isPreferred($0, over: $1, level: urgent) }) { return first }
        }
        return candidate(in: sessions, shown: nil, now: now)
    }

    /// The one ordering within a level: used by AUTO's pick and by the errors group, so they cannot drift apart.
    static func isPreferred(_ lhs: SessionSnapshot, over rhs: SessionSnapshot, level: PriorityLevel) -> Bool {
        let lSince = lhs.state.since
        let rSince = rhs.state.since
        if lSince != rSince {
            return (level == .request || level == .error) ? lSince < rSince : lSince > rSince
        }
        return lhs.id < rhs.id
    }
}
