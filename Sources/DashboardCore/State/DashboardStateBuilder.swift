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
    public func build(sessions: [SessionSnapshot], now: Date, apiEnabled: Bool = true) throws -> DashboardState {
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        return Self.build(sessions: sessions, figures: try cache.figures(now: now), now: now, apiEnabled: apiEnabled)
    }

    public static func build(
        sessions: [SessionSnapshot], figures: ArchiveFigures, now: Date, integrations: [Provider: IntegrationStatus] = [:],
        apiEnabled: Bool = true
    ) -> DashboardState {
        var limits: [Provider: ProviderLimitDisplay] = [:]
        for provider in Provider.allCases {
            limits[provider] = limitDisplay(
                figures.limits[provider] ?? [], recent: figures.recentTokens[provider], apiEnabled: apiEnabled, now: now
            )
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

    /// The primary reading alone fills both windows: a window it lacks is `unavailable`, never taken from another source.
    private static func limitDisplay(
        _ readings: [ProviderLimits], recent: RecentTokens?, apiEnabled: Bool, now: Date
    ) -> ProviderLimitDisplay {
        let primary = QuotaSelection.primary(readings: readings, apiEnabled: apiEnabled, now: now)
        let observedAt = primary?.observedAt ?? now
        return ProviderLimitDisplay(
            fiveHour: display(for: primary?.fiveHour, observedAt: observedAt, recentEffectiveTokens: recent?.fiveHour ?? 0, now: now),
            weekly: display(for: primary?.weekly, observedAt: observedAt, recentEffectiveTokens: recent?.weekly ?? 0, now: now),
            source: primary?.quotaSource ?? .unknown,
            observedAt: primary?.observedAt,
            isDivergent: QuotaSelection.divergence(readings: readings, apiEnabled: apiEnabled, now: now)
        )
    }
}
