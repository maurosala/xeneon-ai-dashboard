import Foundation

public struct DashboardStateBuilder: Sendable {
    private static let secondsPerMinute: TimeInterval = 60

    public let store: UsageStore
    public let calendar: Calendar

    public init(store: UsageStore, calendar: Calendar) {
        self.store = store
        self.calendar = calendar
    }

    public func build(sessions: [SessionSnapshot], now: Date) throws -> DashboardState {
        var limits: [Provider: ProviderLimitDisplay] = [:]
        for provider in Provider.allCases {
            limits[provider] = try limitDisplay(for: provider, now: now)
        }
        let daily = try store.dailyEffectiveTokens(days: AppConstants.statsDays, endingAt: now, calendar: calendar)
        let todayTotal = daily.last?.byProvider.values.reduce(0, +) ?? 0
        return DashboardState(
            limits: limits,
            sessions: sessions,
            waitingCount: sessions.filter { if case .waiting = $0.state { true } else { false } }.count,
            workingCount: sessions.filter { if case .working = $0.state { true } else { false } }.count,
            daily: daily,
            todayTotal: todayTotal,
            topProjectsToday: try store.topProjects(on: now, calendar: calendar, limit: AppConstants.topProjectsCount)
        )
    }

    /// Pure display rule: fresh window → official; elapsed window → reset since observed; none → unavailable.
    public static func display(for window: LimitWindow?, recentEffectiveTokens: Int, now: Date) -> LimitDisplay {
        guard let window else { return .unavailable(recentEffectiveTokens: recentEffectiveTokens) }
        return window.resetsAt > now
            ? .official(window.usedPercent, resetsAt: window.resetsAt)
            : .resetSinceObserved(resetsAt: window.resetsAt)
    }

    private func limitDisplay(for provider: Provider, now: Date) throws -> ProviderLimitDisplay {
        let stored = try store.latestLimits(for: provider)
        return ProviderLimitDisplay(
            fiveHour: try display(stored?.fiveHour, minutes: AppConstants.fiveHourMinutes, provider: provider, now: now),
            weekly: try display(stored?.weekly, minutes: AppConstants.weeklyMinutes, provider: provider, now: now)
        )
    }

    private func display(_ window: LimitWindow?, minutes: Int, provider: Provider, now: Date) throws -> LimitDisplay {
        // Recent tokens are only needed (and queried) when there is no official window.
        let recent = window == nil
            ? try store.effectiveTokens(
                provider: provider,
                since: now.addingTimeInterval(-TimeInterval(minutes) * Self.secondsPerMinute)
            )
            : 0
        return Self.display(for: window, recentEffectiveTokens: recent, now: now)
    }
}
