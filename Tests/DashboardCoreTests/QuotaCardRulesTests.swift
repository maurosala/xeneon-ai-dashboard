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

    @Test func todayIsReadAtTime() {
        let text = QuotaFreshnessFormatter.text(observedAt: date(12, 8, 9, 5), now: date(12, 8, 18, 0), calendar: calendar)
        #expect(text == "letta alle 09:05")
    }

    @Test func yesterdayIsLastDataYesterday() {
        let text = QuotaFreshnessFormatter.text(observedAt: date(12, 7, 23, 59), now: date(12, 8, 0, 10), calendar: calendar)
        #expect(text == "ultimo dato: ieri 23:59")
    }

    @Test func olderIsLastDataWithDayAndMonth() {
        let text = QuotaFreshnessFormatter.text(observedAt: date(11, 30, 14, 7), now: date(12, 8, 18, 0), calendar: calendar)
        #expect(text == "ultimo dato: 30/11 14:07")
    }

    @Test func dayAndTimeFollowTheCalendarTimeZone() {
        // 23:30 in Rome on 7/12 is 22:30 UTC the same day, but 07:30 on 8/12 in Tokyo.
        let observed = date(12, 7, 23, 30)
        let now = date(12, 8, 10, 0)
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        #expect(QuotaFreshnessFormatter.text(observedAt: observed, now: now, calendar: calendar) == "ultimo dato: ieri 23:30")
        #expect(QuotaFreshnessFormatter.text(observedAt: observed, now: now, calendar: tokyo) == "letta alle 07:30")
    }
}

struct LimitWindowRulesTests {
    private let reset = Date(timeIntervalSince1970: 2_000)

    @Test func remainingFractionFillsWhatIsLeft() {
        #expect(LimitDisplay.official(62, resetsAt: reset).remainingFraction == 0.38)
        #expect(LimitDisplay.estimated(140, resetsAt: reset).remainingFraction == 0)
        #expect(LimitDisplay.official(-3, resetsAt: reset).remainingFraction == 1)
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
                         integrations: IntegrationStatus.defaults(codexHasData: true))
        let projected = VisibleProjection.project(full, visible: [.codex])
        #expect(projected.quotaProviders == [.codex])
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

struct StaleDataIndicatorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var reset: Date { now.addingTimeInterval(3600) }

    private func reading(observedAgo: TimeInterval?) -> ProviderLimitDisplay {
        ProviderLimitDisplay(
            fiveHour: .official(10, resetsAt: reset), weekly: .official(5, resetsAt: reset),
            source: .statusLine, observedAt: observedAgo.map { now.addingTimeInterval(-$0) }
        )
    }

    private func state(
        _ limits: [Provider: ProviderLimitDisplay], _ integrations: [Provider: IntegrationStatus] = [:]
    ) -> DashboardState {
        DashboardState(
            limits: limits, sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0,
            topProjectsToday: [], integrations: integrations
        )
    }

    @Test func freshReadingsAndReadyIntegrationsShowNothing() {
        let fresh = state([.claude: reading(observedAgo: 60), .codex: reading(observedAgo: nil)],
                          [.claude: .ready, .codex: .ready, .antigravity: .needsSetup])
        #expect(StaleDataIndicator.providers(in: fresh, now: now) == nil)
    }

    @Test func readingOlderThanTheStaleAgeNamesItsProvider() {
        let stale = state([.claude: reading(observedAgo: 60), .codex: reading(observedAgo: AppConstants.staleLimitsAge + 1)])
        #expect(StaleDataIndicator.providers(in: stale, now: now) == [.codex])
    }

    @Test func readingExactlyAtTheStaleAgeIsStillFresh() {
        let edge = state([.claude: reading(observedAgo: AppConstants.staleLimitsAge)])
        #expect(StaleDataIndicator.providers(in: edge, now: now) == nil)
    }

    @Test func transientErrorNamesItsProviderOnce() {
        let failing = state([.claude: reading(observedAgo: AppConstants.staleLimitsAge + 1)],
                            [.claude: .transientError("timeout"), .codex: .notInstalled])
        #expect(StaleDataIndicator.providers(in: failing, now: now) == [.claude])
    }

    @Test func providersAreListedInProviderOrder() {
        let both = state([.codex: reading(observedAgo: AppConstants.staleLimitsAge * 2)], [.claude: .transientError("x")])
        #expect(StaleDataIndicator.providers(in: both, now: now) == [.claude, .codex])
    }

    @Test func hiddenProvidersAreNotNamed() {
        let full = state([.codex: reading(observedAgo: AppConstants.staleLimitsAge * 2)], [.claude: .transientError("x")])
        let projected = VisibleProjection.project(full, visible: [.claude])
        #expect(StaleDataIndicator.providers(in: projected, now: now) == [.claude])
    }
}
