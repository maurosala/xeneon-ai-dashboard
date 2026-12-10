import Foundation
import DashboardCore

/// Fake data matching mockup A, for the window placeholder and `--render-preview`. The console cases: a divergent
/// Claude read from the API, a Codex whose 5h reset has passed and whose last rollout snapshot is from yesterday
/// (passive aging: no top-bar note, Ruling R7), Antigravity with the reading captured from `agy` 1.5.26 (weekly limit
/// only, used up: the card set to 5H shows the weekly ring), and every session kind (`sessions`); the degraded state
/// adds a failing Claude integration with stale sessions ("⚠ CLAUDE STALE DATA") and no `agy` found; the groups
/// state gives Antigravity the two model groups of the live test, the second never used ("not yet used").
enum PreviewData {
    static let minute: TimeInterval = 60
    static let hour: TimeInterval = 3600
    private static let day: TimeInterval = 86_400
    /// Tokens per "percent" of the mockup bar heights, so that today totals 4,1M.
    private static let tokensPerBarPercent = 74_545

    /// Fixed "now" so that renders are reproducible.
    static let referenceDate = Calendar.current.date(
        from: DateComponents(year: 2026, month: 12, day: 8, hour: 15, minute: 12)
    ) ?? Date(timeIntervalSinceReferenceDate: 0)

    /// Last read of the Anthropic limits, on the Claude card ("14:47").
    static let anthropicUpdatedAt = ago(25 * minute)
    /// Codex's last rollout snapshot: yesterday at 23:40, older than `AppConstants.staleLimitsAge`.
    private static let codexObservedAt = ago(15 * hour + 32 * minute)
    /// The last `agy usage --json` read: one poll ago.
    private static let antigravityObservedAt = ago(minute)
    /// The captured weekly reset (14/12 08:57 UTC), as seen from `referenceDate`.
    private static let antigravityWeeklyReset = ahead(5 * day + 18 * hour + 45 * minute)
    private static let geminiGroup = "Gemini Models"

    /// The design sketch's Mac.
    static let macName = "Mau M4 Pro"
    /// Mockup bar heights (Claude, Codex), oldest day first.
    private static let barHeights: [(claude: Int, codex: Int)] = [
        (20, 30), (40, 10), (55, 5), (25, 0), (35, 8), (10, 0), (5, 0),
        (60, 12), (70, 6), (48, 4), (52, 9), (66, 2), (20, 0), (45, 10),
    ]

    static let officialLimits: [Provider: ProviderLimitDisplay] = [
        .claude: ProviderLimitDisplay(
            fiveHour: .official(62, resetsAt: ahead(hour + 48 * minute)),
            weekly: .official(34, resetsAt: ahead(3 * day)),
            source: .anthropicAPI, observedAt: anthropicUpdatedAt, isDivergent: true
        ),
        .codex: ProviderLimitDisplay(
            fiveHour: .resetSinceObserved(resetsAt: ago(2 * hour)),
            weekly: .estimated(9, resetsAt: ahead(5 * day)),
            source: .codexRollout, observedAt: codexObservedAt
        ),
        .antigravity: antigravityWeeklyOnly,
    ]

    /// The captured response: group "Gemini Models", weekly window only, `remaining_fraction` 0.
    private static let antigravityWeeklyOnly = ProviderLimitDisplay(
        fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .official(100, resetsAt: antigravityWeeklyReset),
        source: .antigravityCLI, observedAt: antigravityObservedAt,
        groups: [QuotaGroupDisplay(
            name: geminiGroup, fiveHour: .unavailable(recentEffectiveTokens: 0),
            weekly: .official(100, resetsAt: antigravityWeeklyReset)
        )]
    )

    /// Two model groups, as read live on 2026-12-10 (`usage-2.39-two-groups-real.json`): Gemini with both windows,
    /// "Claude and GPT models" never used (reset at the Unix epoch: 100 %, "not yet used").
    private static let antigravityTwoGroups: ProviderLimitDisplay = {
        let geminiFiveHour = LimitDisplay.official(4, resetsAt: ahead(4 * hour + 47 * minute))
        let geminiWeekly = LimitDisplay.official(1, resetsAt: ahead(6 * day + 23 * hour))
        return ProviderLimitDisplay(
            fiveHour: geminiFiveHour, weekly: geminiWeekly, source: .antigravityCLI, observedAt: antigravityObservedAt,
            groups: [
                QuotaGroupDisplay(name: geminiGroup, fiveHour: geminiFiveHour, weekly: geminiWeekly),
                QuotaGroupDisplay(name: "Claude and GPT models", fiveHour: .notYetUsed(0), weekly: .notYetUsed(0)),
            ]
        )
    }()

    static let antigravityGroupsLimits = officialLimits.merging([.antigravity: antigravityTwoGroups]) { $1 }

    private static let unknownLimits = ProviderLimitDisplay(
        fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .unavailable(recentEffectiveTokens: 0)
    )

    static let integrations: [Provider: IntegrationStatus] = [.claude: .ready, .codex: .ready, .antigravity: .ready]
    /// Codex signed out of its app-server: its card keeps the last reading with "Log in to Codex to read the quotas".
    static let codexLoginIntegrations = integrations.merging([.codex: .loginRequired]) { $1 }
    /// `claude agents` timing out: the sessions keep their last list, the top bar names Claude. No `agy` found:
    /// "agy CLI not found".
    static let degradedIntegrations = integrations.merging(
        [.claude: .transientError("timeout"), .antigravity: .notInstalled]
    ) { $1 }

    /// Claude without any reading, Codex windows elapsed since a reading of 30/11.
    static let degradedLimits: [Provider: ProviderLimitDisplay] = [
        .claude: ProviderLimitDisplay(
            fiveHour: .unavailable(recentEffectiveTokens: 1_200_000),
            weekly: .unavailable(recentEffectiveTokens: 8_200_000)
        ),
        .codex: ProviderLimitDisplay(
            fiveHour: .resetSinceObserved(resetsAt: ago(20 * minute)),
            weekly: .resetSinceObserved(resetsAt: ago(day)),
            source: .codexRollout, observedAt: ago(8 * day)
        ),
        .antigravity: unknownLimits,
    ]

    static let daily: [DailyTokens] = barHeights.enumerated().map { index, heights in
        let offset = barHeights.count - 1 - index
        let day = Calendar.current.date(byAdding: .day, value: -offset, to: Calendar.current.startOfDay(for: referenceDate))
        return DailyTokens(
            day: day ?? referenceDate,
            byProvider: [.claude: heights.claude * tokensPerBarPercent, .codex: heights.codex * tokensPerBarPercent]
        )
    }

    static func state(
        limits: [Provider: ProviderLimitDisplay], integrations: [Provider: IntegrationStatus],
        sessions: [SessionSnapshot] = sessions, activity: [ActivityEvent] = activity
    ) -> DashboardState {
        DashboardState(
            limits: limits,
            sessions: sessions,
            daily: daily,
            todayTotal: daily.last.map { $0.byProvider.values.reduce(0, +) } ?? 0,
            topProjectsToday: [
                ProjectShare(project: "worker.zero-parser", fraction: 0.38, tokensByProvider: [.claude: 26, .codex: 12]),
                ProjectShare(project: "proqot.com", fraction: 0.22, tokensByProvider: [.claude: 22]),
                ProjectShare(project: "libro-prevenzione-bimbi", fraction: 0.17, tokensByProvider: [.claude: 7, .codex: 10]),
            ],
            sessionTokensToday: PreviewData.sessionTokensToday,
            integrations: integrations,
            activity: activity
        )
    }

    static func ago(_ interval: TimeInterval) -> Date { referenceDate.addingTimeInterval(-interval) }
    private static func ahead(_ interval: TimeInterval) -> Date { referenceDate.addingTimeInterval(interval) }
}

extension DashboardState {
    static let sample = PreviewData.state(limits: PreviewData.officialLimits, integrations: PreviewData.integrations)
    static let sampleCodexLogin = PreviewData.state(
        limits: PreviewData.officialLimits, integrations: PreviewData.codexLoginIntegrations
    )
    static let sampleAntigravityGroups = PreviewData.state(
        limits: PreviewData.antigravityGroupsLimits, integrations: PreviewData.integrations
    )
    /// The sample with five sessions only (the Activity Stream open on the Edge).
    static let sampleQuiet = PreviewData.state(
        limits: PreviewData.officialLimits, integrations: PreviewData.integrations, sessions: PreviewData.quietSessions
    )
    /// The sample with a recent Codex error (the ERRORS group).
    static let sampleAlert = PreviewData.state(
        limits: PreviewData.officialLimits, integrations: PreviewData.integrations, sessions: PreviewData.alertSessions,
        activity: PreviewData.alertActivity
    )
    static let sampleDegraded = PreviewData.state(
        limits: PreviewData.degradedLimits, integrations: PreviewData.degradedIntegrations,
        sessions: PreviewData.staleSessions
    )
}
