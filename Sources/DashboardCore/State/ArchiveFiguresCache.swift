import Foundation

/// Keeps `ArchiveFigures` between ingestion passes so the clock tick never queries the archive.
///
/// - First use and day rollover: everything is read.
/// - After a pass that stored usage: today's bucket, top projects and session tokens are re-read; all the days only when a stored
///   record is older than today (a late file). Limits are re-read only when the pass stored new ones.
/// - Recent tokens (sliding 5 h / 7 d windows, shown only without an official limit) are re-read after new usage or
///   when older than `AppConstants.recentTokensMaxAge`, on passes only.
struct ArchiveFiguresCache {
    private let store: UsageStore
    private let calendar: Calendar
    private var figures: ArchiveFigures?
    private var day: Date?
    private var recentTokensReadAt: Date?

    init(store: UsageStore, calendar: Calendar) {
        self.store = store
        self.calendar = calendar
    }

    /// After an ingestion pass that stored `changes`.
    mutating func figures(now: Date, after changes: ArchiveChanges) throws -> ArchiveFigures {
        guard var cached = figures, day == calendar.startOfDay(for: now) else { return try readAll(now: now) }
        if let earliest = changes.earliestUsage {
            cached.daily = earliest < calendar.startOfDay(for: now)
                ? try readDaily(now: now)
                : cached.daily.dropLast() + (try store.dailyEffectiveTokens(days: 1, endingAt: now, calendar: calendar))
            cached.topProjectsToday = try readTopProjects(now: now)
            cached.sessionTokensToday = try store.sessionTokens(on: now, calendar: calendar)
        }
        if changes.hasNewLimits { cached.limits = try readLimits() }
        if changes.hasNewUsage || changes.hasNewLimits || isRecentTokensStale(now: now) {
            cached.recentTokens = try readRecentTokens(for: cached.limits, now: now)
            recentTokensReadAt = now
        }
        figures = cached
        return cached
    }

    /// The figures last read, without reading anything (nil before the first read).
    var cached: ArchiveFigures? { figures }

    /// Clock tick: the cached figures; only a day rollover (or the first call) reads the archive.
    mutating func figures(now: Date) throws -> ArchiveFigures {
        if let figures, day == calendar.startOfDay(for: now) { return figures }
        return try readAll(now: now)
    }

    // MARK: Reading

    private mutating func readAll(now: Date) throws -> ArchiveFigures {
        let limits = try readLimits()
        let all = ArchiveFigures(
            daily: try readDaily(now: now), topProjectsToday: try readTopProjects(now: now),
            sessionTokensToday: try store.sessionTokens(on: now, calendar: calendar),
            limits: limits, recentTokens: try readRecentTokens(for: limits, now: now)
        )
        figures = all
        day = calendar.startOfDay(for: now)
        recentTokensReadAt = now
        return all
    }

    private func isRecentTokensStale(now: Date) -> Bool {
        guard let recentTokensReadAt else { return true }
        return now.timeIntervalSince(recentTokensReadAt) >= AppConstants.recentTokensMaxAge
    }

    private func readDaily(now: Date) throws -> [DailyTokens] {
        try store.dailyEffectiveTokens(days: AppConstants.statsDays, endingAt: now, calendar: calendar)
    }

    private func readTopProjects(now: Date) throws -> [ProjectShare] {
        try store.projects(on: now, calendar: calendar)
    }

    private func readLimits() throws -> [Provider: [ProviderLimits]] {
        var limits: [Provider: [ProviderLimits]] = [:]
        for provider in Provider.allCases {
            let readings = try store.readings(for: provider)
            if !readings.isEmpty { limits[provider] = readings }
        }
        return limits
    }

    /// For providers where some reading lacks a window (or there is none): whichever reading ends up primary, the
    /// recent tokens are ready to stand in for the missing window.
    private func readRecentTokens(for limits: [Provider: [ProviderLimits]], now: Date) throws -> [Provider: RecentTokens] {
        var recent: [Provider: RecentTokens] = [:]
        for provider in Provider.allCases where Self.lacksWindow(limits[provider] ?? []) {
            recent[provider] = RecentTokens(
                fiveHour: try tokens(provider, minutes: AppConstants.fiveHourMinutes, now: now),
                weekly: try tokens(provider, minutes: AppConstants.weeklyMinutes, now: now)
            )
        }
        return recent
    }

    private static func lacksWindow(_ readings: [ProviderLimits]) -> Bool {
        readings.isEmpty || readings.contains { $0.fiveHour == nil || $0.weekly == nil }
    }

    private func tokens(_ provider: Provider, minutes: Int, now: Date) throws -> Int {
        try store.effectiveTokens(provider: provider, since: now.addingTimeInterval(-TimeInterval(minutes) * AppConstants.secondsPerMinute))
    }
}
