import Foundation

/// Builds the `DashboardState` from session snapshots and the archive figures. The rules are pure (`build(sessions:
/// figures:now:)`, `display(for:observedAt:recentEffectiveTokens:now:)`); `build(sessions:now:)` reads the archive.
public struct DashboardStateBuilder: Sendable {
    public let store: UsageStore
    public let calendar: Calendar

    public init(store: UsageStore, calendar: Calendar) {
        self.store = store
        self.calendar = calendar
    }

    /// Reads every figure from the archive (uncached).
    public func build(sessions: [SessionSnapshot], now: Date) throws -> DashboardState {
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        return Self.build(sessions: sessions, figures: try cache.figures(now: now), now: now)
    }

    public static func build(
        sessions: [SessionSnapshot], figures: ArchiveFigures, now: Date, integrations: [Provider: IntegrationStatus] = [:]
    ) -> DashboardState {
        var limits: [Provider: ProviderLimitDisplay] = [:]
        for provider in Provider.allCases {
            limits[provider] = limitDisplay(figures.limits[provider], recent: figures.recentTokens[provider], now: now)
        }
        return DashboardState(
            limits: limits,
            sessions: sessions.sorted(by: SessionSnapshot.isOrderedBefore),
            waitingCount: sessions.filter(\.state.isWaiting).count,
            workingCount: sessions.filter(\.state.isWorking).count,
            readyCount: sessions.filter(\.state.isReady).count,
            daily: figures.daily,
            todayTotal: figures.daily.last?.byProvider.values.reduce(0, +) ?? 0,
            topProjectsToday: figures.topProjectsToday,
            integrations: integrations
        )
    }

    /// Pure display rule: elapsed window → reset since observed; observed more than `staleLimitsAge` ago → estimate
    /// ("~"); otherwise official; no window → unavailable.
    public static func display(for window: LimitWindow?, observedAt: Date, recentEffectiveTokens: Int, now: Date) -> LimitDisplay {
        guard let window else { return .unavailable(recentEffectiveTokens: recentEffectiveTokens) }
        guard window.resetsAt > now else { return .resetSinceObserved(resetsAt: window.resetsAt) }
        return now.timeIntervalSince(observedAt) > AppConstants.staleLimitsAge
            ? .estimated(window.usedPercent, resetsAt: window.resetsAt)
            : .official(window.usedPercent, resetsAt: window.resetsAt)
    }

    private static func limitDisplay(_ limits: ProviderLimits?, recent: RecentTokens?, now: Date) -> ProviderLimitDisplay {
        let observedAt = limits?.observedAt ?? now
        return ProviderLimitDisplay(
            fiveHour: display(for: limits?.fiveHour, observedAt: observedAt, recentEffectiveTokens: recent?.fiveHour ?? 0, now: now),
            weekly: display(for: limits?.weekly, observedAt: observedAt, recentEffectiveTokens: recent?.weekly ?? 0, now: now)
        )
    }
}
