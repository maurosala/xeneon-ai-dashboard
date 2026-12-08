import Foundation

/// The top bar's discreet "⚠ <PROVIDER> DATI DATATI": which visible providers have degraded data. Pure.
public enum StaleDataIndicator {
    /// `state` is the projected state (`VisibleProjection`), so hidden providers are never named. A provider is
    /// named when its integration is in `transientError`, or when its primary quota reading was observed more than
    /// `AppConstants.staleLimitsAge` ago. Providers come in `Provider` order; `nil` when none is degraded.
    public static func providers(in state: DashboardState, now: Date) -> [Provider]? {
        let degraded = Provider.allCases.filter { provider in
            hasTransientError(state.integrations[provider]) || isStale(state.limits[provider], now: now)
        }
        return degraded.isEmpty ? nil : degraded
    }

    private static func hasTransientError(_ status: IntegrationStatus?) -> Bool {
        if case .transientError = status { return true }
        return false
    }

    private static func isStale(_ display: ProviderLimitDisplay?, now: Date) -> Bool {
        guard let observedAt = display?.observedAt else { return false }
        return now.timeIntervalSince(observedAt) > AppConstants.staleLimitsAge
    }
}
