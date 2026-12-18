import Foundation
import Testing
@testable import DashboardCore

/// Task 6: the pure rules behind the quota cards and the top bar.
struct QuotaFreshnessFormatterTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The card's top-right stamp: the same day rule without the "letta alle" / "ultimo dato:" prefixes.
    @Test func stampTodayIsTheTimeOnly() {
        #expect(QuotaFreshnessFormatter.stamp(observedAt: date(12, 8, 14, 47), now: date(12, 8, 18, 0), calendar: calendar) == "14:47")
    }

    @Test func stampYesterdaySaysIeri() {
        #expect(QuotaFreshnessFormatter.stamp(observedAt: date(12, 7, 23, 40), now: date(12, 8, 0, 10), calendar: calendar) == "yesterday 23:40")
    }

    @Test func stampOlderHasDayAndMonth() {
        #expect(QuotaFreshnessFormatter.stamp(observedAt: date(11, 30, 14, 7), now: date(12, 8, 18, 0), calendar: calendar) == "30/11 14:07")
    }

    @Test func stampFollowsTheCalendarTimeZone() {
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let observed = date(12, 7, 23, 30)
        let now = date(12, 8, 10, 0)
        #expect(QuotaFreshnessFormatter.stamp(observedAt: observed, now: now, calendar: calendar) == "yesterday 23:30")
        #expect(QuotaFreshnessFormatter.stamp(observedAt: observed, now: now, calendar: tokyo) == "07:30")
    }
}

struct LimitWindowRulesTests {
    private let reset = Date(timeIntervalSince1970: 2_000)

    @Test func barOfAWindowNotOfferedFollowsTheOtherWindow() {
        let weeklyOnly = ProviderLimitDisplay(fiveHour: .notOffered, weekly: .official(42, resetsAt: reset))
        #expect(weeklyOnly.barFraction(.fiveHour) == 0.58)
        #expect(weeklyOnly.barFraction(.weekly) == 0.58)

        let both = ProviderLimitDisplay(fiveHour: .official(20, resetsAt: reset), weekly: .official(42, resetsAt: reset))
        #expect(both.barFraction(.fiveHour) == 0.8)

        let missing = ProviderLimitDisplay(
            fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .official(42, resetsAt: reset)
        )
        #expect(missing.barFraction(.fiveHour) == 0)
        #expect(ProviderLimitDisplay(fiveHour: .notOffered, weekly: .notOffered).barFraction(.fiveHour) == 0)
    }

    @Test func remainingFractionFillsWhatIsLeft() {
        #expect(LimitDisplay.official(62, resetsAt: reset).remainingFraction == 0.38)
        #expect(LimitDisplay.estimated(140, resetsAt: reset).remainingFraction == 0)
        #expect(LimitDisplay.official(0, resetsAt: reset).remainingFraction == 1)
        // A group never used shows a full bar.
        #expect(LimitDisplay.notYetUsed(0).remainingFraction == 1)
        #expect(LimitDisplay.resetSinceObserved(resetsAt: reset).remainingFraction == 0)
        #expect(LimitDisplay.unavailable(recentEffectiveTokens: 5).remainingFraction == 0)
    }

    @Test func remainingTextShowsWhatIsLeftOrNothing() {
        #expect(LimitValueFormatter.remaining(.official(62, resetsAt: reset), estimatedPrefix: "~") == "38%")
        #expect(LimitValueFormatter.remaining(.estimated(91.4, resetsAt: reset), estimatedPrefix: "~") == "~9%")
        #expect(LimitValueFormatter.remaining(.official(120, resetsAt: reset), estimatedPrefix: "~") == "0%")
        #expect(LimitValueFormatter.remaining(.resetSinceObserved(resetsAt: reset), estimatedPrefix: "~") == nil)
        #expect(LimitValueFormatter.remaining(.unavailable(recentEffectiveTokens: 9), estimatedPrefix: "~") == nil)
    }

    @Test func windowPicksTheChosenKind() {
        let display = ProviderLimitDisplay(
            fiveHour: .official(62, resetsAt: reset), weekly: .resetSinceObserved(resetsAt: reset)
        )
        #expect(display.window(.fiveHour) == .official(62, resetsAt: reset))
        #expect(display.window(.weekly) == .resetSinceObserved(resetsAt: reset))
    }

    @Test func otherKindSwapsTheWindows() {
        #expect(LimitWindowKind.fiveHour.other == .weekly)
        #expect(LimitWindowKind.weekly.other == .fiveHour)
    }
}

struct ConsoleProviderListsTests {
    private let display = ProviderLimitDisplay(fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .unavailable(recentEffectiveTokens: 0))

    private func state(
        limits: [Provider: ProviderLimitDisplay] = [:], integrations: [Provider: IntegrationStatus] = [:],
        daily: [DailyTokens] = []
    ) -> DashboardState {
        DashboardState(
            limits: limits, sessions: [], waitingCount: 0, workingCount: 0, daily: daily, todayTotal: 0,
            topProjectsToday: [], integrations: integrations
        )
    }

    @Test func quotaCardsFollowTheProjectedStateInProviderOrder() {
        let projected = state(limits: [.codex: display, .claude: display], integrations: [.antigravity: .needsSetup])
        #expect(projected.quotaProviders == [.claude, .codex, .antigravity])
    }

    @Test func hiddenProvidersGetNoCard() {
        let full = state(limits: [.claude: display, .codex: display, .antigravity: display],
                         integrations: IntegrationStatus.defaults(providersWithData: [.codex]))
        let projected = VisibleProjection.project(full, visible: [.codex])
        #expect(projected.quotaProviders == [.codex])
    }

    /// Ruling R4, extended to Antigravity (T3-a): Claude is assumed readable; Codex and Antigravity are ready once any
    /// data of theirs is known, otherwise they have no status until their quota service reports (never "Da configurare"
    /// by default).
    @Test func integrationDefaultsFollowKnownData() {
        #expect(IntegrationStatus.defaults(providersWithData: []) == [.claude: .ready])
        #expect(IntegrationStatus.defaults(providersWithData: [.codex]) == [.claude: .ready, .codex: .ready])
        #expect(IntegrationStatus.defaults(providersWithData: [.antigravity]) == [.claude: .ready, .antigravity: .ready])
        #expect(IntegrationStatus.defaults(providersWithData: Set(Provider.allCases)).values.allSatisfy { $0 == .ready })
    }

    /// Ruling R4: a provider with no tokens in the chart (Antigravity in phase 1) gets no legend entry.
    @Test func chartLegendListsOnlyProvidersWithTokens() {
        let day = Date(timeIntervalSince1970: 0)
        let projected = state(daily: [
            DailyTokens(day: day, byProvider: [.claude: 10, .codex: 0, .antigravity: 0]),
            DailyTokens(day: day, byProvider: [.codex: 3]),
        ])
        #expect(projected.chartProviders == [.claude, .codex])
        #expect(state().chartProviders.isEmpty)
    }
}

/// Ruling R7: only failing connectors, or data that should be fresh and is not, light the indicator.
struct StaleDataIndicatorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var reset: Date { now.addingTimeInterval(3600) }
    private var tooOld: TimeInterval { AppConstants.staleLimitsAge + 1 }

    private func reading(_ source: QuotaSource, observedAgo: TimeInterval?) -> ProviderLimitDisplay {
        ProviderLimitDisplay(
            fiveHour: .official(10, resetsAt: reset), weekly: .official(5, resetsAt: reset),
            source: source, observedAt: observedAgo.map { now.addingTimeInterval(-$0) }
        )
    }

    private func session(_ provider: Provider, _ freshness: SessionFreshness) -> SessionSnapshot {
        SessionSnapshot(provider: provider, sessionId: "\(provider)", project: "p", state: .idle(since: now),
                        lastAction: nil, freshness: freshness)
    }

    private func state(
        _ limits: [Provider: ProviderLimitDisplay], _ integrations: [Provider: IntegrationStatus] = [:],
        sessions: [SessionSnapshot] = []
    ) -> DashboardState {
        DashboardState(
            limits: limits, sessions: sessions, waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0,
            topProjectsToday: [], integrations: integrations
        )
    }

    @Test func freshReadingsAndReadyIntegrationsShowNothing() {
        let fresh = state([.claude: reading(.anthropicAPI, observedAgo: 60), .codex: reading(.codexRollout, observedAgo: nil)],
                          [.claude: .ready, .codex: .ready, .antigravity: .needsSetup],
                          sessions: [session(.claude, .fresh)])
        #expect(StaleDataIndicator.providers(in: fresh, now: now) == nil)
    }

    /// Status line and rollout snapshots age while no session runs: the card's freshness line says so, not the bar.
    @Test func passiveAgingDoesNotTriggerDegraded() {
        let idle = state([.claude: reading(.statusLine, observedAgo: tooOld * 10),
                          .codex: reading(.codexRollout, observedAgo: tooOld * 10)],
                         [.claude: .ready, .codex: .ready])
        #expect(StaleDataIndicator.providers(in: idle, now: now) == nil)
    }

    /// `claude agents` reads failing: the kept list is marked stale.
    @Test func staleAgentsSessionTriggers() {
        let failing = state([:], sessions: [session(.claude, .fresh), session(.codex, .stale(lastReceivedAt: now))])
        #expect(StaleDataIndicator.providers(in: failing, now: now) == [.codex])
    }

    /// The Anthropic API is the primary only while enabled (`QuotaSelection`); an old one means the poller fails.
    @Test func staleAPIFetchTriggers() {
        let failing = state([.claude: reading(.anthropicAPI, observedAgo: tooOld)])
        #expect(StaleDataIndicator.providers(in: failing, now: now) == [.claude])
        let atLimit = state([.claude: reading(.anthropicAPI, observedAgo: AppConstants.staleLimitsAge)])
        #expect(StaleDataIndicator.providers(in: atLimit, now: now) == nil)
    }

    /// The Codex app-server is a provider fetch too: an old primary means its poller fails.
    @Test func staleCodexAppServerFetchTriggers() {
        let failing = state([.codex: reading(.codexAppServer, observedAgo: tooOld)])
        #expect(StaleDataIndicator.providers(in: failing, now: now) == [.codex])
        let fresh = state([.codex: reading(.codexAppServer, observedAgo: AppConstants.staleLimitsAge)])
        #expect(StaleDataIndicator.providers(in: fresh, now: now) == nil)
    }

    /// A status line that replaces the reading (`QuotaCardStatus.keepsReading` false) hides the old fetch, so the bar
    /// does not call it stale for as long as that status lasts; a status that keeps the reading (Ruling R3) does.
    @Test func overdueFetchUnderAReplacingStatusDoesNotTrigger() {
        let old = reading(.codexAppServer, observedAgo: tooOld)
        for status in [IntegrationStatus.quotaNotApplicable, .unsupportedVersion, .needsSetup] {
            #expect(StaleDataIndicator.providers(in: state([.codex: old], [.codex: status]), now: now) == nil)
        }
        for status in [IntegrationStatus.notInstalled, .loginRequired, .ready] {
            #expect(StaleDataIndicator.providers(in: state([.codex: old], [.codex: status]), now: now) == [.codex])
        }
    }

    @Test func transientErrorNamesItsProviderOnce() {
        let failing = state([.claude: reading(.anthropicAPI, observedAgo: tooOld)],
                            [.claude: .transientError("timeout"), .codex: .notInstalled],
                            sessions: [session(.claude, .stale(lastReceivedAt: now))])
        #expect(StaleDataIndicator.providers(in: failing, now: now) == [.claude])
    }

    @Test func providersAreListedInProviderOrder() {
        let both = state([:], [.codex: .transientError("x")], sessions: [session(.claude, .stale(lastReceivedAt: now))])
        #expect(StaleDataIndicator.providers(in: both, now: now) == [.claude, .codex])
    }

    @Test func hiddenProvidersAreNotNamed() {
        let full = state([:], [.claude: .transientError("x")], sessions: [session(.codex, .stale(lastReceivedAt: now))])
        let projected = VisibleProjection.project(full, visible: [.claude])
        #expect(StaleDataIndicator.providers(in: projected, now: now) == [.claude])
    }
}
