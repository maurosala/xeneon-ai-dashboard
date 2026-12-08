import Foundation
import Testing
@testable import DashboardCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15))!

private func record(_ id: String, at timestamp: Date, output: Int, provider: Provider = .claude) -> UsageRecord {
    UsageRecord(id: id, provider: provider, sessionId: "s", project: "p", timestamp: timestamp, tokens: TokenUsage(output: output))
}

private func today(_ figures: ArchiveFigures) -> Int {
    figures.daily.last?.byProvider.values.reduce(0, +) ?? 0
}

@Suite struct ArchiveFiguresCacheTests {
    @Test func tickNeverReadsTheArchiveWithinTheSameDay() throws {
        let store = try UsageStore(inMemory: ())
        try store.insert([record("a", at: now.addingTimeInterval(-60), output: 10)])
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        #expect(today(try cache.figures(now: now)) == 10)

        // Stored behind the cache's back: a tick keeps the cached figures.
        try store.insert([record("b", at: now, output: 5)])
        #expect(today(try cache.figures(now: now.addingTimeInterval(5))) == 10)
    }

    @Test func passWithoutNewUsageKeepsTheCachedStatistics() throws {
        let store = try UsageStore(inMemory: ())
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        _ = try cache.figures(now: now, after: .none)
        try store.insert([record("b", at: now, output: 5)])
        #expect(today(try cache.figures(now: now.addingTimeInterval(1), after: .none)) == 0)
    }

    @Test func newRowsOfTodayRefreshOnlyTodaysBucketAndTopProjects() throws {
        let store = try UsageStore(inMemory: ())
        let yesterday = now.addingTimeInterval(-24 * 3600)
        try store.insert([record("y", at: yesterday, output: 100)])
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        let first = try cache.figures(now: now, after: .none)
        #expect(first.daily.dropLast().last?.byProvider[.claude] == 100)

        // A row for yesterday stored behind the cache's back is not re-read: only today's bucket is.
        try store.insert([record("y2", at: yesterday, output: 1), record("t", at: now, output: 7)])
        let updated = try cache.figures(now: now.addingTimeInterval(1), after: ArchiveChanges(earliestUsage: now))
        #expect(today(updated) == 7)
        #expect(updated.daily.dropLast().last?.byProvider[.claude] == 100)
        #expect(updated.daily.count == AppConstants.statsDays)
        #expect(updated.topProjectsToday.first?.project == "p")
    }

    @Test func newRowsOlderThanTodayRereadEveryDay() throws {
        let store = try UsageStore(inMemory: ())
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        _ = try cache.figures(now: now, after: .none)
        let threeDaysAgo = now.addingTimeInterval(-3 * 24 * 3600)
        try store.insert([record("late", at: threeDaysAgo, output: 9)])
        let updated = try cache.figures(now: now.addingTimeInterval(1), after: ArchiveChanges(earliestUsage: threeDaysAgo))
        #expect(updated.daily[AppConstants.statsDays - 4].byProvider[.claude] == 9)
    }

    @Test func dayRolloverRereadsEverythingEvenOnATick() throws {
        let store = try UsageStore(inMemory: ())
        try store.insert([record("a", at: now, output: 10)])
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        _ = try cache.figures(now: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        try store.insert([record("b", at: tomorrow, output: 3)])

        let rolled = try cache.figures(now: tomorrow)
        #expect(today(rolled) == 3)
        #expect(rolled.daily.dropLast().last?.byProvider[.claude] == 10)
        #expect(calendar.isDate(try #require(rolled.daily.last).day, inSameDayAs: tomorrow))
    }

    @Test func limitsAreRereadOnlyWhenThePassStoredNewOnes() throws {
        let store = try UsageStore(inMemory: ())
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        _ = try cache.figures(now: now, after: .none)
        let window = LimitWindow(usedPercent: 12, windowMinutes: AppConstants.fiveHourMinutes, resetsAt: now.addingTimeInterval(3600))
        try store.saveReading(ProviderLimits(provider: .codex, fiveHour: window, weekly: nil, observedAt: now))

        #expect(try cache.figures(now: now, after: .none).limits[.codex] == nil)
        #expect(try cache.figures(now: now, after: ArchiveChanges(hasNewLimits: true)).limits[.codex]?.first?.fiveHour == window)
    }

    @Test func recentTokensAreRereadAfterTheMaxAgeOrNewUsage() throws {
        let store = try UsageStore(inMemory: ())
        var cache = ArchiveFiguresCache(store: store, calendar: calendar)
        #expect(try cache.figures(now: now, after: .none).recentTokens[.claude] == RecentTokens(fiveHour: 0, weekly: 0))
        try store.insert([record("a", at: now, output: 4)])

        let soon = now.addingTimeInterval(AppConstants.recentTokensMaxAge - 1)
        #expect(try cache.figures(now: soon, after: .none).recentTokens[.claude]?.fiveHour == 0)
        let later = now.addingTimeInterval(AppConstants.recentTokensMaxAge)
        #expect(try cache.figures(now: later, after: .none).recentTokens[.claude]?.fiveHour == 4)

        try store.insert([record("b", at: later, output: 1)])
        #expect(try cache.figures(now: later, after: ArchiveChanges(earliestUsage: later)).recentTokens[.claude]?.fiveHour == 5)
    }
}

@Test func archiveChangesMergeKeepsTheEarliestUsageAndAnyNewLimits() {
    let early = now.addingTimeInterval(-3600)
    let merged = ArchiveChanges(earliestUsage: now).merged(with: ArchiveChanges(earliestUsage: early, hasNewLimits: true))
    #expect(merged == ArchiveChanges(earliestUsage: early, hasNewLimits: true))
    #expect(ArchiveChanges.none.merged(with: .none) == .none)
    #expect(ArchiveChanges(hasNewLimits: true).merged(with: ArchiveChanges(earliestUsage: now)).hasNewUsage)
}
