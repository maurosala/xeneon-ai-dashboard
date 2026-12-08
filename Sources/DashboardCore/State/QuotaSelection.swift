import Foundation

/// Which reading a provider's card shows, and whether the fresh readings disagree. Pure; readings are never merged.
public enum QuotaSelection {
    /// With the API enabled, its reading wins while it is fresh (observed within `AppConstants.staleLimitsAge`, so a
    /// successful poll always refreshes it in time). Otherwise the newest reading by `observedAt` among the allowed
    /// ones, a stale API reading included. API readings are ignored while the API is disabled.
    public static func primary(readings: [ProviderLimits], apiEnabled: Bool, now: Date) -> ProviderLimits? {
        let usable = allowed(readings, apiEnabled: apiEnabled)
        let freshFetch = usable.filter { $0.quotaSource.isProviderFetch && isFresh($0, now: now) }
        return freshFetch.max(by: isOlder) ?? usable.max(by: isOlder)
    }

    /// True when two readings, both fresh, give the same still-open window percentages more than
    /// `AppConstants.quotaDivergenceThreshold` points apart. API readings do not count while the API is disabled.
    public static func divergence(readings: [ProviderLimits], apiEnabled: Bool, now: Date) -> Bool {
        let fresh = allowed(readings, apiEnabled: apiEnabled).filter { isFresh($0, now: now) }
        for (index, first) in fresh.enumerated() {
            for second in fresh[(index + 1)...] where differ(first.fiveHour, second.fiveHour, now: now)
                || differ(first.weekly, second.weekly, now: now) {
                return true
            }
        }
        return false
    }

    private static func allowed(_ readings: [ProviderLimits], apiEnabled: Bool) -> [ProviderLimits] {
        apiEnabled ? readings : readings.filter { !$0.quotaSource.isProviderFetch }
    }

    private static func isFresh(_ reading: ProviderLimits, now: Date) -> Bool {
        now.timeIntervalSince(reading.observedAt) <= AppConstants.staleLimitsAge
    }

    private static func isOlder(_ lhs: ProviderLimits, _ rhs: ProviderLimits) -> Bool {
        lhs.observedAt < rhs.observedAt
    }

    private static func differ(_ lhs: LimitWindow?, _ rhs: LimitWindow?, now: Date) -> Bool {
        guard let lhs, let rhs, lhs.resetsAt > now, rhs.resetsAt > now else { return false }
        return abs(lhs.usedPercent - rhs.usedPercent) > AppConstants.quotaDivergenceThreshold
    }
}
