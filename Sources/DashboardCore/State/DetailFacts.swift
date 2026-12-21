import Foundation

/// The facts the detail panel reads from the projected state beyond the session itself (design §4): the overview,
/// a session's latest events and the category of its failure. Pure.
extension SystemOverview {
    /// Counts as the session list groups them at `now`, the integration problems, the latest state changes.
    public static func make(_ state: DashboardState, now: Date) -> SystemOverview {
        make(state, groups: SessionGroups.make(state.sessions, now: now))
    }

    public static func make(_ state: DashboardState, groups: SessionGroups) -> SystemOverview {
        return SystemOverview(
            requests: groups.requests.count,
            errors: groups.errors.count,
            working: groups.working.count,
            ready: groups.ready.count,
            inactive: groups.inactive.count,
            problems: IntegrationProblem.list(state.integrations),
            recent: Array(state.activity.lazy.filter(\.isPrimary).prefix(AppConstants.detailRecentEventCount))
        )
    }
}

extension IntegrationProblem {
    /// Each provider whose integration cannot give data, in `Provider` order. Not problems: `.ready`; `.disabled`
    /// (the user turned the source off); `.quotaNotApplicable` (an API account is read fine, it has no quota). A
    /// provider without a status yet (`IntegrationStatus.defaults`) has none either.
    public static func list(_ integrations: [Provider: IntegrationStatus]) -> [IntegrationProblem] {
        Provider.allCases.compactMap { provider in
            integrations[provider].flatMap(kind).map { IntegrationProblem(provider: provider, kind: $0) }
        }
    }

    private static func kind(_ status: IntegrationStatus) -> Kind? {
        switch status {
        case .ready, .disabled, .quotaNotApplicable: nil
        case .transientError(let reason): .readFailed(reason)
        case .needsSetup, .loginRequired, .unsupportedVersion, .notInstalled:
            QuotaCardStatus.make(status: status).map(Kind.status)
        }
    }
}

extension DashboardState {
    /// The session's latest Activity Stream events, newest first, at most `limit` (tool changes included).
    public func recentActivity(
        of sessionID: SessionSnapshot.ID, limit: Int = AppConstants.detailRecentEventCount
    ) -> [ActivityEvent] {
        Array(activity.lazy.filter { $0.sessionKey == sessionID }.prefix(limit))
    }

    /// The category of the API error that ended the session's turn: the one the relay sent with the request text,
    /// else the one of the session's latest failure in the stream. `nil` when neither knows it (Codex, Antigravity,
    /// a failure replayed from the hook log), never an older failure's.
    public func failureKind(of sessionID: SessionSnapshot.ID) -> StopFailureKind? {
        if let failure = requests[sessionID]?.failure { return failure }
        let latestFailure = activity.first { event in
            if case .failed = event.kind { event.sessionKey == sessionID } else { false }
        }
        guard case .failed(let kind) = latestFailure?.kind else { return nil }
        return kind
    }
}
