import Foundation

/// Builds the `quota` command's report with the quota cards' rules: the primary reading from `QuotaSelection`
/// (no source disabled: the command does not read the app's settings), each window from
/// `DashboardStateBuilder.display`. Pure.
public enum QuotaReportBuilder {
    private static let percentPrecision: Double = 10

    /// Providers in `Provider.allCases` order; one without any reading is left out.
    public static func report(readings: [Provider: [ProviderLimits]], now: Date) -> QuotaReport {
        let providers = Provider.allCases.compactMap { provider in
            providerReport(readings[provider] ?? [], now: now)
        }
        return QuotaReport(generatedAt: now, providers: providers)
    }

    private static func providerReport(_ readings: [ProviderLimits], now: Date) -> ProviderQuotaReport? {
        guard let primary = QuotaSelection.primary(readings: readings, disabledSources: [], now: now) else { return nil }
        let observedAt = primary.observedAt
        return ProviderQuotaReport(
            provider: primary.provider,
            source: primary.quotaSource,
            observedAt: observedAt,
            ageSeconds: max(Int(now.timeIntervalSince(observedAt)), 0),
            sourcesDisagree: QuotaSelection.divergence(readings: readings, disabledSources: [], now: now),
            fiveHour: window(primary.fiveHour, observedAt: observedAt, now: now, notOffered: primary.isNotOffered(.fiveHour)),
            weekly: window(primary.weekly, observedAt: observedAt, now: now, notOffered: primary.isNotOffered(.weekly)),
            groups: (primary.groups ?? []).map { group in
                QuotaGroupReport(
                    name: group.name,
                    fiveHour: window(group.fiveHour, observedAt: observedAt, now: now),
                    weekly: window(group.weekly, observedAt: observedAt, now: now)
                )
            }
        )
    }

    private static func window(_ window: LimitWindow?, observedAt: Date, now: Date, notOffered: Bool = false) -> QuotaWindowReport {
        let display = DashboardStateBuilder.display(
            for: window, observedAt: observedAt, recentEffectiveTokens: 0, now: now, notOffered: notOffered
        )
        let remaining = display.remainingPercent.map(rounded)
        switch display {
        case .official(let used, let resetsAt):
            return QuotaWindowReport(status: .official, remainingPercent: remaining, usedPercent: rounded(used), resetsAt: resetsAt)
        case .estimated(let used, let resetsAt):
            return QuotaWindowReport(status: .estimated, remainingPercent: remaining, usedPercent: rounded(used), resetsAt: resetsAt)
        case .notYetUsed(let used):
            return QuotaWindowReport(status: .notYetUsed, remainingPercent: remaining, usedPercent: rounded(used), resetsAt: nil)
        case .resetSinceObserved(let resetsAt):
            return QuotaWindowReport(status: .resetSinceObserved, remainingPercent: nil, usedPercent: nil, resetsAt: resetsAt)
        case .notOffered:
            return QuotaWindowReport(status: .notOffered, remainingPercent: nil, usedPercent: nil, resetsAt: nil)
        case .unavailable:
            return QuotaWindowReport(status: .unavailable, remainingPercent: nil, usedPercent: nil, resetsAt: nil)
        }
    }

    private static func rounded(_ percent: Double) -> Double {
        (percent * percentPrecision).rounded() / percentPrecision
    }
}
