public struct DashboardState: Equatable, Sendable {
    public let limits: [Provider: ProviderLimitDisplay]
    public let sessions: [SessionSnapshot]
    public let waitingCount: Int
    public let workingCount: Int
    public let daily: [DailyTokens]
    public let todayTotal: Int
    public let topProjectsToday: [ProjectShare]
    public let ingestionError: String?

    public init(
        limits: [Provider: ProviderLimitDisplay],
        sessions: [SessionSnapshot],
        waitingCount: Int,
        workingCount: Int,
        daily: [DailyTokens],
        todayTotal: Int,
        topProjectsToday: [ProjectShare],
        ingestionError: String? = nil
    ) {
        self.limits = limits
        self.sessions = sessions
        self.waitingCount = waitingCount
        self.workingCount = workingCount
        self.daily = daily
        self.todayTotal = todayTotal
        self.topProjectsToday = topProjectsToday
        self.ingestionError = ingestionError
    }
}

extension DashboardState {
    /// Nothing known yet (before the first import completes).
    public static let empty = DashboardState(
        limits: [:], sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0, topProjectsToday: []
    )

    /// The same state with a different ingestion error.
    public func withIngestionError(_ error: String?) -> DashboardState {
        DashboardState(
            limits: limits, sessions: sessions, waitingCount: waitingCount, workingCount: workingCount,
            daily: daily, todayTotal: todayTotal, topProjectsToday: topProjectsToday, ingestionError: error
        )
    }
}
