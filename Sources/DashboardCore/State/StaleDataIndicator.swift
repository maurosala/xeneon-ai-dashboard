import Foundation

/// The top bar's discreet "⚠ <PROVIDER> DATI DATATI": which visible providers have a failing connector, or data that
/// should be fresh and is not (Ruling R7). Pure.
public enum StaleDataIndicator {
    /// `state` is the projected state (`VisibleProjection`), so hidden providers are never named. A provider is named
    /// when its integration is in `transientError`, when one of its sessions is `.stale` (the `claude agents` reads are
    /// failing), or when its primary quota reading is a provider fetch (the Anthropic API or the Codex app-server) observed
    /// more than `AppConstants.staleLimitsAge` ago (the poller is failing; `QuotaSelection` makes a fetch primary
    /// only while its source is enabled). Passive snapshots
    /// (status line, rollout) that age while no session runs never count: the card's freshness line shows their age.
    /// Nor does an old fetch the card does not draw, because its status line replaces it (`QuotaCardStatus`).
    /// Providers come in `Provider` order; `nil` when none is degraded.
    public static func providers(in state: DashboardState, now: Date) -> [Provider]? {
        let degraded = Provider.allCases.filter { provider in
            hasTransientError(state.integrations[provider])
                || state.sessions.contains { $0.provider == provider && isStale($0.freshness) }
                || isOverdueFetch(state.limits[provider], integration: state.integrations[provider], now: now)
        }
        return degraded.isEmpty ? nil : degraded
    }

    private static func hasTransientError(_ status: IntegrationStatus?) -> Bool {
        if case .transientError = status { return true }
        return false
    }

    private static func isStale(_ freshness: SessionFreshness) -> Bool {
        if case .stale = freshness { return true }
        return false
    }

    private static func isOverdueFetch(
        _ display: ProviderLimitDisplay?, integration: IntegrationStatus?, now: Date
    ) -> Bool {
        guard let display, display.source.isProviderFetch, let observedAt = display.observedAt,
              QuotaCardStatus.showsReadout(integration: integration, hasReading: display.hasReading) else { return false }
        return now.timeIntervalSince(observedAt) > AppConstants.staleLimitsAge
    }
}
