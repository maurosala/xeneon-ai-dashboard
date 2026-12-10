public struct DashboardState: Equatable, Sendable {
    public let limits: [Provider: ProviderLimitDisplay]
    public let sessions: [SessionSnapshot]
    public let waitingCount: Int
    public let workingCount: Int
    public let readyCount: Int
    public let daily: [DailyTokens]
    public let todayTotal: Int
    /// Every project of today with its tokens per provider; the top N for display comes from `VisibleProjection`.
    public let topProjectsToday: [ProjectShare]
    public let ingestionError: String?
    /// Whether each provider can be read; see `IntegrationStatus.defaults`.
    public let integrations: [Provider: IntegrationStatus]
    /// The request text of each session that waits or failed, by session id. In memory only (`PendingRequestStore`).
    public let requests: [SessionSnapshot.ID: RequestText]

    public init(
        limits: [Provider: ProviderLimitDisplay],
        sessions: [SessionSnapshot],
        waitingCount: Int,
        workingCount: Int,
        readyCount: Int = 0,
        daily: [DailyTokens],
        todayTotal: Int,
        topProjectsToday: [ProjectShare],
        ingestionError: String? = nil,
        integrations: [Provider: IntegrationStatus] = [:],
        requests: [SessionSnapshot.ID: RequestText] = [:]
    ) {
        self.limits = limits
        self.sessions = sessions
        self.waitingCount = waitingCount
        self.workingCount = workingCount
        self.readyCount = readyCount
        self.daily = daily
        self.todayTotal = todayTotal
        self.topProjectsToday = topProjectsToday
        self.ingestionError = ingestionError
        self.integrations = integrations
        self.requests = requests
    }
}

extension DashboardState {
    /// A state whose counts come from `sessions` as the sessions zone groups them (`SessionGroups`), so the top bar,
    /// the ticker and the zone header always agree: a session whose process ended counts in none of them.
    public init(
        limits: [Provider: ProviderLimitDisplay], sessions: [SessionSnapshot], daily: [DailyTokens], todayTotal: Int,
        topProjectsToday: [ProjectShare], ingestionError: String? = nil, integrations: [Provider: IntegrationStatus] = [:],
        requests: [SessionSnapshot.ID: RequestText] = [:]
    ) {
        // Requests, working and ready counts do not depend on the clock (only the errors group does), so no `now`.
        let groups = SessionGroups.make(sessions, now: .distantPast)
        self.init(
            limits: limits, sessions: sessions, waitingCount: groups.requests.count, workingCount: groups.working.count,
            readyCount: groups.ready.count, daily: daily, todayTotal: todayTotal, topProjectsToday: topProjectsToday,
            ingestionError: ingestionError, integrations: integrations, requests: requests
        )
    }

    /// Nothing known yet (before the first import completes).
    public static let empty = DashboardState(
        limits: [:], sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0, topProjectsToday: []
    )

    /// Providers with a quota card, in `Provider` order: those the (projected) state knows limits or an integration
    /// status for. Hidden providers are already gone from a projected state.
    public var quotaProviders: [Provider] {
        Provider.allCases.filter { limits[$0] != nil || integrations[$0] != nil }
    }

    /// Providers in the token chart legend, in `Provider` order: those with tokens on any day (Ruling R4: no legend
    /// for a provider that has no data, such as Antigravity in phase 1).
    public var chartProviders: [Provider] {
        Provider.allCases.filter { provider in daily.contains { ($0.byProvider[provider] ?? 0) > 0 } }
    }

    /// The same state with a different ingestion error.
    public func withIngestionError(_ error: String?) -> DashboardState {
        DashboardState(
            limits: limits, sessions: sessions, waitingCount: waitingCount, workingCount: workingCount, readyCount: readyCount,
            daily: daily, todayTotal: todayTotal, topProjectsToday: topProjectsToday, ingestionError: error,
            integrations: integrations, requests: requests
        )
    }

    /// The same state with other request texts.
    public func withRequests(_ requests: [SessionSnapshot.ID: RequestText]) -> DashboardState {
        DashboardState(
            limits: limits, sessions: sessions, waitingCount: waitingCount, workingCount: workingCount, readyCount: readyCount,
            daily: daily, todayTotal: todayTotal, topProjectsToday: topProjectsToday, ingestionError: ingestionError,
            integrations: integrations, requests: requests
        )
    }
}
