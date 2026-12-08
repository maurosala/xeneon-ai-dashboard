import Foundation

/// Which reading a provider's card shows, and whether the fresh readings disagree. Pure; readings are never merged.
public enum QuotaSelection {
    /// The reading from the most recent provider fetch: with the API enabled, its reading wins. Otherwise (API
    /// disabled, or no API reading) the newest passive snapshot by `observedAt`; API readings are ignored while
    /// the API is disabled.
    public static func primary(readings: [ProviderLimits], apiEnabled: Bool) -> ProviderLimits? {
        let usable = apiEnabled ? readings : readings.filter { !$0.quotaSource.isProviderFetch }
        if let fetched = usable.filter({ $0.quotaSource.isProviderFetch }).max(by: isOlder) { return fetched }
        return usable.max(by: isOlder)
    }

    /// True when two readings, both not older than `AppConstants.staleLimitsAge`, give the same still-open window
    /// percentages more than `AppConstants.quotaDivergenceThreshold` points apart.
    public static func divergence(readings: [ProviderLimits], now: Date) -> Bool {
        let fresh = readings.filter { now.timeIntervalSince($0.observedAt) <= AppConstants.staleLimitsAge }
        for (index, first) in fresh.enumerated() {
            for second in fresh[(index + 1)...] where differ(first.fiveHour, second.fiveHour, now: now)
                || differ(first.weekly, second.weekly, now: now) {
                return true
            }
        }
        return false
    }

    private static func isOlder(_ lhs: ProviderLimits, _ rhs: ProviderLimits) -> Bool {
        lhs.observedAt < rhs.observedAt
    }

    private static func differ(_ lhs: LimitWindow?, _ rhs: LimitWindow?, now: Date) -> Bool {
        guard let lhs, let rhs, lhs.resetsAt > now, rhs.resetsAt > now else { return false }
        return abs(lhs.usedPercent - rhs.usedPercent) > AppConstants.quotaDivergenceThreshold
    }
}
