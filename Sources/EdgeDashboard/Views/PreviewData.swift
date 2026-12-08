import Foundation
import DashboardCore

/// Fake data matching mockup A, for the window placeholder and `--render-preview`. The console cases (Task 6):
/// a divergent Claude read from the API, a Codex whose 5h reset has passed and whose last rollout snapshot is from
/// yesterday (passive aging: no top-bar note, Ruling R7), Antigravity needing setup; the degraded state adds a
/// failing Claude integration ("⚠ CLAUDE DATI DATATI").
enum PreviewData {
    private static let minute: TimeInterval = 60
    private static let hour: TimeInterval = 3600
    private static let day: TimeInterval = 86_400
    /// Tokens per "percent" of the mockup bar heights, so that today totals 4,1M.
    private static let tokensPerBarPercent = 74_545

    /// Fixed "now" so that renders are reproducible.
    static let referenceDate = Calendar.current.date(
        from: DateComponents(year: 2026, month: 12, day: 8, hour: 15, minute: 12)
    ) ?? Date(timeIntervalSinceReferenceDate: 0)

    /// Last read of the Anthropic limits shown by the ticker ("ANTHROPIC 14:47").
    static let anthropicUpdatedAt = ago(25 * minute)
    /// Codex's last rollout snapshot: yesterday at 23:40, older than `AppConstants.staleLimitsAge`.
    private static let codexObservedAt = ago(15 * hour + 32 * minute)

    /// The design sketch's Mac.
    static let macName = "Mau M4 Pro"
    /// The snapshots show Standard; their controls do nothing.
    static let actions = ConsoleActions(
        showStatistics: {}, showSettings: { _ in }, selectLimit: { _, _ in }, windowMode: .fixed(.window)
    )

    /// Mockup bar heights (Claude, Codex), oldest day first.
    private static let barHeights: [(claude: Int, codex: Int)] = [
        (20, 30), (40, 10), (55, 5), (25, 0), (35, 8), (10, 0), (5, 0),
        (60, 12), (70, 6), (48, 4), (52, 9), (66, 2), (20, 0), (45, 10),
    ]

    static let sessions: [SessionSnapshot] = [
        session(.claude, "worker.zero-parser", .waiting(.permission, since: ago(6 * minute)), "Bash npm test"),
        session(.claude, "proqot.com", .ready(since: ago(2 * minute)), nil),
        session(.claude, "tacticalwasp.com", .working(since: ago(minute)), "WebSearch"),
        session(.codex, "pdf-order-reader", .working(since: ago(3 * minute)), "running tests"),
        session(.claude, "libro-prevenzione-bimbi", .working(since: ago(14 * minute)), "Edit capitolo-04.md"),
        session(.codex, "radews.com", .idle(since: ago(hour + 5 * minute)), "Read README.md"),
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
        .antigravity: unknownLimits,
    ]

    private static let unknownLimits = ProviderLimitDisplay(
        fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .unavailable(recentEffectiveTokens: 0)
    )

    static let integrations: [Provider: IntegrationStatus] = [.claude: .ready, .codex: .ready, .antigravity: .needsSetup]
    /// `claude agents` timing out: the sessions keep their last list, the top bar names Claude.
    static let degradedIntegrations = integrations.merging([.claude: .transientError("timeout")]) { $1 }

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
        limits: [Provider: ProviderLimitDisplay], integrations: [Provider: IntegrationStatus]
    ) -> DashboardState {
        DashboardState(
            limits: limits,
            sessions: sessions,
            waitingCount: sessions.filter(\.state.isWaiting).count,
            workingCount: sessions.filter(\.state.isWorking).count,
            readyCount: sessions.filter(\.state.isReady).count,
            daily: daily,
            todayTotal: daily.last.map { $0.byProvider.values.reduce(0, +) } ?? 0,
            topProjectsToday: [
                ProjectShare(project: "worker.zero-parser", fraction: 0.38, tokensByProvider: [.claude: 26, .codex: 12]),
                ProjectShare(project: "proqot.com", fraction: 0.22, tokensByProvider: [.claude: 22]),
                ProjectShare(project: "libro-prevenzione-bimbi", fraction: 0.17, tokensByProvider: [.claude: 7, .codex: 10]),
            ],
            integrations: integrations
        )
    }

    private static func ago(_ interval: TimeInterval) -> Date { referenceDate.addingTimeInterval(-interval) }
    private static func ahead(_ interval: TimeInterval) -> Date { referenceDate.addingTimeInterval(interval) }

    private static func session(_ provider: Provider, _ project: String, _ state: SessionState, _ action: String?) -> SessionSnapshot {
        SessionSnapshot(provider: provider, sessionId: project, project: project, state: state, lastAction: action)
    }
}

extension DashboardState {
    static let sample = PreviewData.state(limits: PreviewData.officialLimits, integrations: PreviewData.integrations)
    static let sampleDegraded = PreviewData.state(
        limits: PreviewData.degradedLimits, integrations: PreviewData.degradedIntegrations
    )
}
