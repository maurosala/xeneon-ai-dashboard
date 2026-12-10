import Foundation

/// Effective tokens of a provider in the last 5 hours and 7 days: shown when no official limit is known.
public struct RecentTokens: Equatable, Sendable {
    public let fiveHour: Int
    public let weekly: Int

    public init(fiveHour: Int, weekly: Int) {
        self.fiveHour = fiveHour
        self.weekly = weekly
    }
}

/// Everything the dashboard shows that comes from the archive (statistics and limits), read once and cached.
public struct ArchiveFigures: Equatable, Sendable {
    /// `AppConstants.statsDays` buckets ending with today, oldest first.
    public var daily: [DailyTokens]
    /// Every project of today, not cut to a top N: `TopProjects.rank` does that for the providers shown.
    public var topProjectsToday: [ProjectShare]
    /// Effective tokens of today per session, keyed "provider:sessionId" (`SessionSnapshot.ID`), by the same formula as
    /// the day total (`TokenUsage.effectiveTotal`).
    public var sessionTokensToday: [String: Int]
    /// Every reading per provider (one per source); a provider without readings is absent.
    public var limits: [Provider: [ProviderLimits]]
    /// Only for providers with a missing limit window.
    public var recentTokens: [Provider: RecentTokens]

    public init(
        daily: [DailyTokens], topProjectsToday: [ProjectShare], sessionTokensToday: [String: Int] = [:],
        limits: [Provider: [ProviderLimits]], recentTokens: [Provider: RecentTokens]
    ) {
        self.daily = daily
        self.topProjectsToday = topProjectsToday
        self.sessionTokensToday = sessionTokensToday
        self.limits = limits
        self.recentTokens = recentTokens
    }

    /// Nothing read yet: shown while the first ingestion pass is still filling the archive.
    public static let none = ArchiveFigures(daily: [], topProjectsToday: [], limits: [:], recentTokens: [:])
}
