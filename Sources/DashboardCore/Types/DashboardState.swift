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
        integrations: [Provider: IntegrationStatus] = [:]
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
    }
}

extension DashboardState {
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

    public var idleCount: Int {
        sessions.filter { if case .idle = $0.state { true } else { false } }.count
    }

    /// Counts in the header of a list showing `filter`: each describes rows the list shows. The list without waiting
    /// sessions (single-column layout) also shows idle ones, so it counts them apart from the working ones.
    public func headerCounts(for filter: SessionFilter) -> [SessionCount] {
        switch filter {
        case .all: [SessionCount(.waiting, waitingCount), SessionCount(.working, workingCount)]
        case .waiting: [SessionCount(.waiting, waitingCount)]
        case .notWaiting: [SessionCount(.working, workingCount)] + (idleCount > 0 ? [SessionCount(.idle, idleCount)] : [])
        }
    }

    /// The same state with a different ingestion error.
    public func withIngestionError(_ error: String?) -> DashboardState {
        DashboardState(
            limits: limits, sessions: sessions, waitingCount: waitingCount, workingCount: workingCount, readyCount: readyCount,
            daily: daily, todayTotal: todayTotal, topProjectsToday: topProjectsToday, ingestionError: error,
            integrations: integrations
        )
    }
}
