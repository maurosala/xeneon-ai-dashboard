import Foundation
import Testing
@testable import DashboardCore

/// The `quota` command's report: the cards' rules applied to stored readings, rendered as JSON or text.
struct QuotaReportTests {
    private static let now = Date(timeIntervalSince1970: 1_796_780_000) // Wed 2026-12-09 01:33:20 UTC
    private static let inTwoHours = now.addingTimeInterval(2 * 3600) // 03:33 the same day
    private static let inThreeDays = now.addingTimeInterval(3 * 86400 + 3600) // Sat 02:33

    private func window(_ used: Double, resetsAt: Date = inTwoHours, minutes: Int = 300) -> LimitWindow {
        LimitWindow(usedPercent: used, windowMinutes: minutes, resetsAt: resetsAt)
    }

    private func reading(
        _ provider: Provider = .codex, fiveHour: LimitWindow?, weekly: LimitWindow? = nil,
        ageSeconds: TimeInterval = 40, source: QuotaSource = .codexAppServer, groups: [QuotaGroupReading]? = nil
    ) -> ProviderLimits {
        ProviderLimits(
            provider: provider, fiveHour: fiveHour, weekly: weekly, observedAt: Self.now.addingTimeInterval(-ageSeconds),
            source: source, groups: groups
        )
    }

    private func onlyProvider(_ readings: [ProviderLimits]) throws -> ProviderQuotaReport {
        let report = QuotaReportBuilder.report(readings: [readings[0].provider: readings], now: Self.now)
        return try #require(report.providers.first)
    }

    @Test func freshReadingIsOfficialWithRemainingAndReset() throws {
        let provider = try onlyProvider([reading(fiveHour: window(44))])
        #expect(provider.fiveHour == QuotaWindowReport(
            status: .official, remainingPercent: 56, usedPercent: 44, resetsAt: Self.inTwoHours
        ))
        #expect(provider.ageSeconds == 40)
        #expect(provider.observedAt == Self.now.addingTimeInterval(-40))
        #expect(provider.source == .codexAppServer)
    }

    @Test func readingOlderThanStaleAgeIsEstimated() throws {
        let provider = try onlyProvider([reading(fiveHour: window(44), ageSeconds: 31 * 60)])
        #expect(provider.fiveHour.status == .estimated)
        #expect(provider.fiveHour.remainingPercent == 56)
    }

    @Test func missingWindowIsUnavailable() throws {
        let provider = try onlyProvider([reading(fiveHour: nil, weekly: window(21, resetsAt: Self.inThreeDays, minutes: 10080))])
        #expect(provider.fiveHour == QuotaWindowReport(status: .unavailable, remainingPercent: nil, usedPercent: nil, resetsAt: nil))
        #expect(provider.weekly.remainingPercent == 79)
    }

    @Test func overQuotaLeavesZero() throws {
        let provider = try onlyProvider([reading(fiveHour: window(104))])
        #expect(provider.fiveHour.remainingPercent == 0)
        #expect(provider.fiveHour.usedPercent == 104)
    }

    @Test func elapsedWindowIsResetSinceObserved() throws {
        let elapsed = Self.now.addingTimeInterval(-60)
        let provider = try onlyProvider([reading(fiveHour: window(90, resetsAt: elapsed))])
        #expect(provider.fiveHour == QuotaWindowReport(
            status: .resetSinceObserved, remainingPercent: nil, usedPercent: nil, resetsAt: elapsed
        ))
    }

    @Test func notYetUsedWindowIsAllLeft() throws {
        let provider = try onlyProvider([reading(fiveHour: .notYetUsed(usedPercent: 0, windowMinutes: 300))])
        #expect(provider.fiveHour == QuotaWindowReport(status: .notYetUsed, remainingPercent: 100, usedPercent: 0, resetsAt: nil))
    }

    @Test func windowNotOfferedByThePlanIsReportedAsSuch() throws {
        let weeklyOnly = ProviderLimits(
            provider: .codex, fiveHour: nil, weekly: window(0, resetsAt: Self.inThreeDays, minutes: 10080),
            observedAt: Self.now.addingTimeInterval(-40), source: .codexAppServer, windowsNotOffered: [.fiveHour]
        )
        let report = QuotaReportBuilder.report(readings: [.codex: [weeklyOnly]], now: Self.now)
        let provider = try #require(report.providers.first)
        #expect(provider.fiveHour == QuotaWindowReport(status: .notOffered, remainingPercent: nil, usedPercent: nil, resetsAt: nil))
        let json = try #require(try JSONSerialization.jsonObject(with: QuotaReportFormatter.json(report)) as? [String: Any])
        let fiveHour = try #require(((json["providers"] as? [[String: Any]])?.first)?["fiveHour"] as? [String: Any])
        #expect(fiveHour["status"] as? String == "notOffered")
        let text = QuotaReportFormatter.text(report, now: Self.now, timeZone: TimeZone(identifier: "UTC")!)
        #expect(text.contains("5h  no limit on this plan\n"))
    }

    @Test func percentagesAreRoundedToOneDecimal() throws {
        let provider = try onlyProvider([reading(fiveHour: window(11.830055713653564))])
        #expect(provider.fiveHour.usedPercent == 11.8)
        #expect(provider.fiveHour.remainingPercent == 88.2)
    }

    @Test func freshProviderFetchWinsOverNewerSnapshot() throws {
        let fetch = reading(fiveHour: window(44), ageSeconds: 120, source: .codexAppServer)
        let snapshot = reading(fiveHour: window(46), ageSeconds: 10, source: .codexRollout)
        let provider = try onlyProvider([snapshot, fetch])
        #expect(provider.source == .codexAppServer)
        #expect(provider.fiveHour.usedPercent == 44)
        #expect(!provider.sourcesDisagree)
    }

    @Test func disagreeingFreshSourcesAreFlagged() throws {
        let fetch = reading(fiveHour: window(10), source: .codexAppServer)
        let snapshot = reading(fiveHour: window(40), source: .codexRollout)
        #expect(try onlyProvider([fetch, snapshot]).sourcesDisagree)
    }

    @Test func antigravityGroupsAreReported() throws {
        let gemini = QuotaGroupReading(name: "Gemini Models", fiveHour: window(12), weekly: window(18, resetsAt: Self.inThreeDays))
        let others = QuotaGroupReading(name: "Claude and GPT models", fiveHour: window(0), weekly: nil)
        let provider = try onlyProvider([reading(
            .antigravity, fiveHour: window(12), weekly: window(18, resetsAt: Self.inThreeDays), source: .antigravityCLI,
            groups: [gemini, others]
        )])
        #expect(provider.groups.map(\.name) == ["Gemini Models", "Claude and GPT models"])
        #expect(provider.groups[0].fiveHour.remainingPercent == 88)
        #expect(provider.groups[1].weekly.status == .unavailable)
    }

    @Test func providersWithoutReadingsAreLeftOut() {
        let report = QuotaReportBuilder.report(
            readings: [.codex: [reading(fiveHour: window(44))], .claude: []], now: Self.now
        )
        #expect(report.providers.map(\.provider) == [.codex])
        #expect(report.generatedAt == Self.now)
    }

    @Test func providersFollowTheProviderOrder() {
        let report = QuotaReportBuilder.report(
            readings: [
                .antigravity: [reading(.antigravity, fiveHour: window(1), source: .antigravityCLI)],
                .claude: [reading(.claude, fiveHour: window(2), source: .anthropicAPI)],
            ],
            now: Self.now
        )
        #expect(report.providers.map(\.provider) == [.claude, .antigravity])
    }

    @Test func jsonUsesTheSpecKeysAndOmitsAbsentValues() throws {
        let report = QuotaReportBuilder.report(readings: [.codex: [reading(fiveHour: window(44))]], now: Self.now)
        let json = try #require(
            try JSONSerialization.jsonObject(with: QuotaReportFormatter.json(report)) as? [String: Any]
        )
        #expect(Set(json.keys) == ["generatedAt", "providers"])
        #expect(json["generatedAt"] as? String == "2026-12-09T01:33:20Z")
        let provider = try #require((json["providers"] as? [[String: Any]])?.first)
        #expect(Set(provider.keys) == [
            "provider", "source", "observedAt", "ageSeconds", "sourcesDisagree", "fiveHour", "weekly", "groups",
        ])
        #expect(provider["provider"] as? String == "codex")
        #expect(provider["source"] as? String == "codexAppServer")
        let fiveHour = try #require(provider["fiveHour"] as? [String: Any])
        #expect(Set(fiveHour.keys) == ["status", "remainingPercent", "usedPercent", "resetsAt"])
        #expect(fiveHour["status"] as? String == "official")
        let weekly = try #require(provider["weekly"] as? [String: Any])
        #expect(Set(weekly.keys) == ["status"])
        #expect(weekly["status"] as? String == "unavailable")
    }

    @Test func textMatchesTheSpecLayout() {
        let codex = reading(fiveHour: window(44), weekly: window(21, resetsAt: Self.inThreeDays, minutes: 10080))
        let report = QuotaReportBuilder.report(readings: [.codex: [codex]], now: Self.now)
        let text = QuotaReportFormatter.text(report, now: Self.now, timeZone: TimeZone(identifier: "UTC")!)
        #expect(text == """
        codex  (codexAppServer, read 40 s ago)
          5h  56% left  resets 03:33
          7d  79% left  resets Sat 02:33

        """)
    }

    /// A reset six days or more away carries its date: "Wed 09:00" would read as today's (a weekly window that has
    /// just started resets on the same weekday next week).
    @Test func textGivesTheDateOfAResetAWeekAway() {
        let nextWeek = Self.now.addingTimeInterval(7 * 86400 - 3600) // Wed 2026-12-16 00:33, the weekday of now
        let codex = reading(fiveHour: window(44), weekly: window(1, resetsAt: nextWeek, minutes: 10080))
        let report = QuotaReportBuilder.report(readings: [.codex: [codex]], now: Self.now)
        let text = QuotaReportFormatter.text(report, now: Self.now, timeZone: TimeZone(identifier: "UTC")!)
        #expect(text.contains("7d  99% left  resets Wed 16 Dec 00:33"))
    }

    @Test func textMarksEachStatus() {
        let elapsed = Self.now.addingTimeInterval(-60)
        let stale = reading(fiveHour: window(44), weekly: window(90, resetsAt: elapsed), ageSeconds: 2 * 3600)
        let report = QuotaReportBuilder.report(readings: [.codex: [stale]], now: Self.now)
        let text = QuotaReportFormatter.text(report, now: Self.now, timeZone: TimeZone(identifier: "UTC")!)
        #expect(text == """
        codex  (codexAppServer, read 2 h ago)
          5h  ~56% left  resets 03:33
          7d  reset since last read

        """)
    }

    @Test func textListsGroupsAndDisagreement() {
        let gemini = QuotaGroupReading(name: "Gemini Models", fiveHour: window(11.8), weekly: window(18.4, resetsAt: Self.inThreeDays))
        let others = QuotaGroupReading(
            name: "Claude and GPT models", fiveHour: .notYetUsed(usedPercent: 0, windowMinutes: 300), weekly: nil
        )
        let antigravity = reading(
            .antigravity, fiveHour: window(11.8), weekly: window(18.4, resetsAt: Self.inThreeDays), ageSeconds: 150,
            source: .antigravityCLI, groups: [gemini, others]
        )
        let codexFetch = reading(fiveHour: window(10), source: .codexAppServer)
        let codexSnapshot = reading(fiveHour: window(40), source: .codexRollout)
        let report = QuotaReportBuilder.report(
            readings: [.antigravity: [antigravity], .codex: [codexFetch, codexSnapshot]], now: Self.now
        )
        let text = QuotaReportFormatter.text(report, now: Self.now, timeZone: TimeZone(identifier: "UTC")!)
        #expect(text == """
        codex  (codexAppServer, read 40 s ago · sources disagree)
          5h  90% left  resets 03:33
          7d  no data
        antigravity  (antigravityCLI, read 2 min ago)
          5h  88.2% left  resets 03:33
          7d  81.6% left  resets Sat 02:33
          Gemini Models          5h 88.2% left · 7d 81.6% left
          Claude and GPT models  5h 100% left (not used yet) · 7d no data

        """)
    }
}
