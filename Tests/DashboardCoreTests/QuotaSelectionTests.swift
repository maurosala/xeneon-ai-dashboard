import Foundation
import Testing
@testable import DashboardCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let reset = now.addingTimeInterval(3600)

private func window(_ used: Double) -> LimitWindow {
    LimitWindow(usedPercent: used, windowMinutes: 300, resetsAt: reset)
}

private func reading(
    _ source: QuotaSource?, five: Double? = nil, weekly: Double? = nil, age: TimeInterval = 0, provider: Provider = .claude
) -> ProviderLimits {
    ProviderLimits(
        provider: provider, fiveHour: five.map(window), weekly: weekly.map(window),
        observedAt: now.addingTimeInterval(-age), source: source
    )
}

@Test func apiReadingWinsWhenEnabled() {
    let api = reading(.anthropicAPI, five: 10, age: 600)
    let statusLine = reading(.statusLine, five: 50, age: 5)
    #expect(QuotaSelection.primary(readings: [statusLine, api], disabledSources: [], now: now) == api)
    #expect(QuotaSelection.primary(readings: [statusLine, api], disabledSources: [.anthropicAPI], now: now) == statusLine)
}

@Test func newestPassiveSnapshotWinsWithoutAPI() {
    let older = reading(.statusLine, five: 10, age: 600)
    let newer = reading(.codexRollout, five: 20, age: 60)
    let legacy = reading(nil, five: 30, age: 3000)
    #expect(QuotaSelection.primary(readings: [older, legacy, newer], disabledSources: [], now: now) == newer)
    #expect(QuotaSelection.primary(readings: [], disabledSources: [], now: now) == nil)
}

@Test func sourcesAreNeverMerged() {
    let statusLine = reading(.statusLine, five: 40)
    let api = reading(.anthropicAPI, weekly: 25)
    let primary = QuotaSelection.primary(readings: [statusLine, api], disabledSources: [], now: now)
    #expect(primary == api)
    let display = DashboardStateBuilder.build(
        sessions: [],
        figures: ArchiveFigures(daily: [], topProjectsToday: [], limits: [.claude: [statusLine, api]], recentTokens: [:]),
        now: now
    ).limits[.claude]
    #expect(display?.fiveHour == .unavailable(recentEffectiveTokens: 0))
    #expect(display?.weekly == .official(25, resetsAt: reset))
    #expect(display?.source == .anthropicAPI)
    #expect(display?.observedAt == api.observedAt)
}

@Test func divergenceAboveFivePoints() {
    #expect(QuotaSelection.divergence(readings: [reading(.statusLine, five: 40), reading(.anthropicAPI, five: 46)], disabledSources: [], now: now))
    #expect(!QuotaSelection.divergence(readings: [reading(.statusLine, five: 40), reading(.anthropicAPI, five: 44)], disabledSources: [], now: now))
    #expect(!QuotaSelection.divergence(readings: [reading(.statusLine, five: 40), reading(.anthropicAPI, five: 45)], disabledSources: [], now: now))
}

@Test func divergenceIgnoresStaleReadingsAndMissingWindows() {
    let stale = AppConstants.staleLimitsAge + 1
    #expect(!QuotaSelection.divergence(readings: [reading(.statusLine, five: 10, age: stale), reading(.anthropicAPI, five: 90)], disabledSources: [], now: now))
    #expect(!QuotaSelection.divergence(readings: [reading(.statusLine, five: 10), reading(.anthropicAPI, weekly: 90)], disabledSources: [], now: now))
    #expect(QuotaSelection.divergence(readings: [reading(.statusLine, weekly: 10), reading(.anthropicAPI, weekly: 90)], disabledSources: [], now: now))
    #expect(!QuotaSelection.divergence(readings: [reading(.statusLine, five: 10)], disabledSources: [], now: now))
}

@Test func passedResetIsAwaitingUpdateNotZero() {
    let display = DashboardStateBuilder.display(
        for: LimitWindow(usedPercent: 80, windowMinutes: 300, resetsAt: now.addingTimeInterval(-1)),
        observedAt: now.addingTimeInterval(-60), recentEffectiveTokens: 0, now: now
    )
    #expect(display == .resetSinceObserved(resetsAt: now.addingTimeInterval(-1)))
    #expect(display.remainingPercent == nil)
    #expect(display.remainingFraction == 0)
}

@Test func remainingIsHundredMinusUsedClamped() {
    #expect(LimitDisplay.official(38, resetsAt: reset).remainingPercent == 62)
    #expect(LimitDisplay.estimated(120, resetsAt: reset).remainingPercent == 0)
    #expect(LimitDisplay.official(-5, resetsAt: reset).remainingPercent == 100)
    #expect(LimitDisplay.unavailable(recentEffectiveTokens: 3).remainingPercent == nil)
}

@Test func quotaSourceFlagsTheProviderFetches() {
    #expect(QuotaSource.allCases.filter(\.isProviderFetch) == [.anthropicAPI, .codexAppServer, .antigravityCLI])
}

@Test func parsersTagTheirSource() throws {
    let api = AnthropicUsageParser.parse(
        data: Data(#"{"five_hour":{"utilization":10,"resets_at":"2030-01-01T00:00:00Z"}}"#.utf8), observedAt: now
    )
    #expect(api?.source == .anthropicAPI)
    let line = ClaudeLimitsParser.parse(
        data: Data(#"{"rate_limits":{"five_hour":{"used_percentage":5,"resets_at":1900000000}}}"#.utf8), observedAt: now
    )
    #expect(line?.source == .statusLine)
}

@Test func apiReadingOlderThanStaleAgeLosesToFreshStatusLine() {
    let staleAPI = reading(.anthropicAPI, five: 10, age: AppConstants.staleLimitsAge + 1)
    let statusLine = reading(.statusLine, five: 50, age: 5)
    #expect(QuotaSelection.primary(readings: [staleAPI, statusLine], disabledSources: [], now: now) == statusLine)
    // Still the newest when it is the only one, or when nothing is fresher.
    #expect(QuotaSelection.primary(readings: [staleAPI], disabledSources: [], now: now) == staleAPI)
    let olderLine = reading(.statusLine, five: 50, age: AppConstants.staleLimitsAge + 600)
    #expect(QuotaSelection.primary(readings: [olderLine, staleAPI], disabledSources: [], now: now) == staleAPI)
}

@Test func divergenceIgnoresAPIReadingWhenDisabled() {
    let readings = [reading(.statusLine, five: 40), reading(.anthropicAPI, five: 60)]
    #expect(QuotaSelection.divergence(readings: readings, disabledSources: [], now: now))
    #expect(!QuotaSelection.divergence(readings: readings, disabledSources: [.anthropicAPI], now: now))
}

@Test func codexAppServerReadingWinsOverRolloutWhileFresh() {
    let fetch = reading(.codexAppServer, five: 10, age: 600, provider: .codex)
    let rollout = reading(.codexRollout, five: 50, age: 5, provider: .codex)
    #expect(QuotaSelection.primary(readings: [rollout, fetch], disabledSources: [], now: now) == fetch)
    let staleFetch = reading(.codexAppServer, five: 10, age: AppConstants.staleLimitsAge + 1, provider: .codex)
    #expect(QuotaSelection.primary(readings: [rollout, staleFetch], disabledSources: [], now: now) == rollout)
}

@Test func disabledAnthropicDoesNotDropCodexFetch() {
    let fetch = reading(.codexAppServer, five: 10, age: 600, provider: .codex)
    let rollout = reading(.codexRollout, five: 50, age: 5, provider: .codex)
    #expect(QuotaSelection.primary(readings: [rollout, fetch], disabledSources: [.anthropicAPI], now: now) == fetch)
    #expect(QuotaSelection.primary(readings: [rollout, fetch], disabledSources: [.codexAppServer], now: now) == rollout)
}
