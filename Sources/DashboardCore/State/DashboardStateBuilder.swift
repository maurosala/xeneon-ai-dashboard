import Foundation

/// Builds the `DashboardState` from session snapshots (named and filtered by `SessionTitles`) and the archive
/// figures. The rules are pure (`build(sessions:
/// figures:now:)`, `display(for:observedAt:recentEffectiveTokens:now:)`); `build(sessions:now:)` reads the archive.
public struct DashboardStateBuilder: Sendable {
    public let store: UsageStore
    public let calendar: Calendar

    public init(store: UsageStore, calendar: Calendar) {
        self.store = store
        self.calendar = calendar
    }

    /// Reads every figure from the archive (uncached).
    public func build(sessions: [SessionSnapshot], now: Date, disabledSources: Set<QuotaSource> = []) throws -> DashboardState {
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        return Self.build(sessions: sessions, figures: try cache.figures(now: now), now: now, disabledSources: disabledSources)
    }

    public static func build(
        sessions: [SessionSnapshot], figures: ArchiveFigures, now: Date, integrations: [Provider: IntegrationStatus] = [:],
        disabledSources: Set<QuotaSource> = [], titles: SessionTitles = .none
    ) -> DashboardState {
        var limits: [Provider: ProviderLimitDisplay] = [:]
        for provider in Provider.allCases {
            limits[provider] = limitDisplay(
                figures.limits[provider] ?? [], recent: figures.recentTokens[provider], disabledSources: disabledSources, now: now
            )
        }
        return DashboardState(
            limits: limits,
            sessions: SessionTitling.apply(titles, to: sessions).sorted(by: SessionSnapshot.isOrderedBefore),
            daily: figures.daily,
            todayTotal: figures.daily.last?.byProvider.values.reduce(0, +) ?? 0,
            topProjectsToday: figures.topProjectsToday,
            sessionTokensToday: figures.sessionTokensToday,
            integrations: integrations
        )
    }

    /// Pure display rule: no window, or a corrupt used share (negative or not finite: Ruling R9) → unavailable, never
    /// an invented level; a window that has not started (reset before 2000) → not yet used, whatever the reading's
    /// age; elapsed window → reset since observed; observed more than `staleLimitsAge` ago → estimate ("~");
    /// otherwise official. A finite share over 100 is kept: over quota is real, and shows 0% remaining. No window
    /// that the reading says the plan does not have (`notOffered`) → not offered, never unavailable.
    public static func display(
        for window: LimitWindow?, observedAt: Date, recentEffectiveTokens: Int, now: Date, notOffered: Bool = false
    ) -> LimitDisplay {
        if window == nil, notOffered { return .notOffered }
        guard let window, isValid(window.usedPercent) else { return .unavailable(recentEffectiveTokens: recentEffectiveTokens) }
        guard !window.isNotYetUsed else { return .notYetUsed(window.usedPercent) }
        guard window.resetsAt > now else { return .resetSinceObserved(resetsAt: window.resetsAt) }
        return now.timeIntervalSince(observedAt) > AppConstants.staleLimitsAge
            ? .estimated(window.usedPercent, resetsAt: window.resetsAt)
            : .official(window.usedPercent, resetsAt: window.resetsAt)
    }

    private static func isValid(_ usedPercent: Double) -> Bool {
        usedPercent.isFinite && usedPercent >= 0
    }

    /// The primary reading alone fills both windows and the groups: a window it lacks is `unavailable`, never taken
    /// from another source.
    private static func limitDisplay(
        _ readings: [ProviderLimits], recent: RecentTokens?, disabledSources: Set<QuotaSource>, now: Date
    ) -> ProviderLimitDisplay {
        let primary = QuotaSelection.primary(readings: readings, disabledSources: disabledSources, now: now)
        let observedAt = primary?.observedAt ?? now
        return ProviderLimitDisplay(
            fiveHour: display(
                for: primary?.fiveHour, observedAt: observedAt, recentEffectiveTokens: recent?.fiveHour ?? 0, now: now,
                notOffered: primary?.isNotOffered(.fiveHour) ?? false
            ),
            weekly: display(
                for: primary?.weekly, observedAt: observedAt, recentEffectiveTokens: recent?.weekly ?? 0, now: now,
                notOffered: primary?.isNotOffered(.weekly) ?? false
            ),
            source: primary?.quotaSource ?? .unknown,
            observedAt: primary?.observedAt,
            isDivergent: QuotaSelection.divergence(readings: readings, disabledSources: disabledSources, now: now),
            groups: (primary?.groups ?? []).map { groupDisplay($0, observedAt: observedAt, now: now) }
        )
    }

    /// A group's windows under the same rule as the primary ones. Token counts are not kept per group, so a window a
    /// group lacks is unavailable with none.
    private static func groupDisplay(_ group: QuotaGroupReading, observedAt: Date, now: Date) -> QuotaGroupDisplay {
        QuotaGroupDisplay(
            name: group.name,
            fiveHour: display(for: group.fiveHour, observedAt: observedAt, recentEffectiveTokens: 0, now: now),
            weekly: display(for: group.weekly, observedAt: observedAt, recentEffectiveTokens: 0, now: now)
        )
    }
}
