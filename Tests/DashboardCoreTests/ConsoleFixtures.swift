import Foundation
@testable import DashboardCore

let consoleT0 = Date(timeIntervalSince1970: 1_800_000_000)

func session(_ provider: Provider, _ id: String, _ state: SessionState) -> SessionSnapshot {
    SessionSnapshot(provider: provider, sessionId: id, project: "p", state: state, lastAction: nil)
}

func consoleState(_ sessions: [SessionSnapshot]) -> DashboardState {
    let display = ProviderLimitDisplay(fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .unavailable(recentEffectiveTokens: 0))
    return DashboardState(
        limits: Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, display) }),
        sessions: sessions,
        waitingCount: sessions.filter(\.state.isWaiting).count,
        workingCount: sessions.filter(\.state.isWorking).count,
        readyCount: sessions.filter(\.state.isReady).count,
        daily: [DailyTokens(day: consoleT0, byProvider: [.claude: 10, .codex: 5])],
        todayTotal: 15,
        topProjectsToday: [
            ProjectShare(project: "p", fraction: 1, tokensByProvider: [.claude: 10, .codex: 5]),
        ],
        integrations: IntegrationStatus.defaults(codexHasData: true)
    )
}
