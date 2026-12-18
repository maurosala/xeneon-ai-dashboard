import Foundation
import DashboardCore

/// Fake data matching mockup A, for the window placeholder and `--render-preview`. The console cases: a divergent
/// Claude read from the API, a Codex whose 5h reset has passed and whose last rollout snapshot is from yesterday
/// (passive aging: no top-bar note, Ruling R7), Antigravity with the reading captured from `agy` 1.5.26 (weekly limit
/// only, used up: the card set to 5H shows the weekly ring), and every session kind (`sessions`); the degraded state
/// adds a failing Claude integration with stale sessions ("⚠ CLAUDE STALE DATA") and no `agy` found; the groups
/// state gives Antigravity the two model groups of the live test, the second never used (a full bar), and Codex a plan
/// without the 5h limit. Every state but the degraded one carries the sample burn rates (`burn`).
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
    /// The top bar's CPU and memory: the CPU busy, the memory at rest.
    static let systemLoad = SystemLoad(
        cpuPercent: 23, cpuLevel: LoadLevel(cpuPercent: 23),
        memory: SystemLoad.Memory(percent: 41, level: .normal)
    )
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
    /// "Claude and GPT models" never used (reset at the Unix epoch: 100 %, a full bar).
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

    /// A Codex plan with the weekly limit only: "— No limit on this plan" beside a bar that
    /// follows the weekly share.
    private static let codexWeeklyOnly = ProviderLimitDisplay(
        fiveHour: .notOffered, weekly: .official(42, resetsAt: ahead(4 * day + 8 * hour)),
        source: .codexAppServer, observedAt: ago(minute)
    )

    static let antigravityGroupsLimits = officialLimits.merging(
        [.antigravity: antigravityTwoGroups, .codex: codexWeeklyOnly]
    ) { $1 }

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

    /// Minutes between two quota samples of the previews.
    private static let sampleStep: TimeInterval = 10 * minute
    /// Used percentages every `sampleStep`, oldest first, ending now: Claude's 5h climbing to its 62 % at a busy
    /// pace, its weekly creeping to 34 %, Antigravity's weekly flat at 100 % (0 %/h); Antigravity's 5h (the groups
    /// state) with a gap where no sample was taken. Codex has no official sample: "—" over a flat line. The degraded
    /// state has none at all.
    private static let burnSamples: [Provider: [LimitWindowKind: [Double?]]] = [
        .claude: [
            .fiveHour: [15.5, 16.8, 18.5, 20.7, 23.2, 26, 29, 31.7, 33.8, 35.7, 37.7, 40.2, 43.2, 46.7, 50.3, 53.7,
                        56.7, 59.3, 62],
            .weekly: [31.2, 31.3, 31.4, 31.6, 31.8, 31.9, 32.1, 32.4, 32.6, 32.7, 32.9, 33.1, 33.3, 33.4, 33.5,
                      33.6, 33.7, 33.9, 34],
        ],
        .antigravity: [
            .fiveHour: [0.17, 0.26, 0.38, 0.53, 0.71, nil, nil, nil, 1.43, 1.61, 1.84, 2.11, 2.41, 2.74, 3.04, 3.31,
                        3.55, 3.77, 4],
            .weekly: Array(repeating: 100, count: 19),
        ],
    ]

    /// `QuotaBurn` of `burnSamples` at `referenceDate`.
    static let burn: [Provider: [LimitWindowKind: QuotaBurn]] = Dictionary(uniqueKeysWithValues: burnSamples.map {
        provider, windows in
        (provider, Dictionary(uniqueKeysWithValues: windows.map { window, used in
            (window, QuotaBurn.make(samples: samples(provider, window, used: used), now: referenceDate))
        }))
    })

    /// One sample per `sampleStep` ending at `referenceDate`; a `nil` is a step with no sample.
    private static func samples(_ provider: Provider, _ window: LimitWindowKind, used: [Double?]) -> [QuotaSample] {
        used.enumerated().compactMap { index, percent in
            percent.map {
                QuotaSample(
                    provider: provider, window: window, usedPercent: $0,
                    observedAt: ago(Double(used.count - 1 - index) * sampleStep)
                )
            }
        }
    }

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
        sessions: [SessionSnapshot] = sessions, activity: [ActivityEvent] = activity,
        burn: [Provider: [LimitWindowKind: QuotaBurn]] = burn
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
            activity: activity,
            burn: burn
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
        sessions: PreviewData.staleSessions, burn: [:]
    )
}
