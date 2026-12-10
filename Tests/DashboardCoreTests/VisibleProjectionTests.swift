import Testing
@testable import DashboardCore

private let mixed = consoleState([
    session(.claude, "a", .waiting(.permission, since: consoleT0)),
    session(.claude, "b", .working(since: consoleT0)),
    session(.codex, "c", .waiting(.question, since: consoleT0)),
    session(.codex, "d", .ready(since: consoleT0)),
    session(.codex, "e", .working(since: consoleT0)),
])

@Test func hiddenProviderVanishesFromEveryCount() {
    let projected = VisibleProjection.project(mixed, visible: [.claude])
    #expect(projected.sessions.map(\.sessionId) == ["a", "b"])
    #expect(projected.waitingCount == 1)
    #expect(projected.workingCount == 1)
    #expect(projected.readyCount == 0)
    #expect(Set(projected.limits.keys) == [.claude])
    #expect(Set(projected.integrations.keys) == [.claude])
    #expect(projected.daily.first?.byProvider == [.claude: 10])
    #expect(projected.todayTotal == 10)
    #expect(projected.topProjectsToday == [ProjectShare(project: "p", fraction: 1, tokensByProvider: [.claude: 10])])
}

@Test func allVisibleChangesNothing() {
    #expect(VisibleProjection.project(mixed, visible: Set(Provider.allCases)) == mixed)
}

@Test func zeroVisibleEmptiesEverything() {
    let projected = VisibleProjection.project(mixed, visible: [])
    #expect(projected.sessions.isEmpty)
    #expect(projected.limits.isEmpty)
    #expect(projected.integrations.isEmpty)
    #expect(projected.topProjectsToday.isEmpty)
    #expect(projected.todayTotal == 0)
    #expect(projected.waitingCount == 0 && projected.workingCount == 0 && projected.readyCount == 0)
}

private func share(_ project: String, claude: Int = 0, codex: Int = 0) -> ProjectShare {
    ProjectShare(project: project, fraction: 0, tokensByProvider: [.claude: claude, .codex: codex])
}

@Test func hiddenProviderRecomputesTopProjects() {
    let base = consoleState([])
    let state = DashboardState(
        limits: base.limits, sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0,
        topProjectsToday: [share("mixed", claude: 60, codex: 40), share("codex-only", codex: 50), share("claude-only", claude: 10)]
    )
    let all = VisibleProjection.project(state, visible: Set(Provider.allCases)).topProjectsToday
    #expect(all.map(\.project) == ["mixed", "codex-only", "claude-only"])
    let expectedAll: [Double] = [100.0 / 160.0, 50.0 / 160.0, 10.0 / 160.0]
    #expect(all.map(\.fraction) == expectedAll)

    let claudeOnly = VisibleProjection.project(state, visible: [.claude]).topProjectsToday
    #expect(claudeOnly.map(\.project) == ["mixed", "claude-only"])
    let expectedClaude: [Double] = [60.0 / 70.0, 10.0 / 70.0]
    #expect(claudeOnly.map(\.fraction) == expectedClaude)
}

@Test func projectOutsideTopNEntersAfterHidingProvider() {
    let base = consoleState([])
    let state = DashboardState(
        limits: base.limits, sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0,
        topProjectsToday: [share("x1", codex: 90), share("x2", codex: 80), share("x3", codex: 70), share("low", claude: 5)]
    )
    #expect(VisibleProjection.project(state, visible: Set(Provider.allCases)).topProjectsToday.map(\.project) == ["x1", "x2", "x3"])
    #expect(VisibleProjection.project(state, visible: [.claude]).topProjectsToday.map(\.project) == ["low"])
}

@Test func topProjectsTieBreaksByNameAscending() {
    let ranked = TopProjects.rank([share("b", claude: 5), share("a", claude: 5)], visible: [.claude])
    #expect(ranked.map(\.project) == ["a", "b"])
}

/// The statistics colour a project's bar by the provider with most of its tokens; a tie goes to the first in
/// `Provider` order, and a project without tokens has none.
@Test func projectTopProviderHasMostTokens() {
    #expect(share("a", claude: 5, codex: 9).topProvider == .codex)
    #expect(share("b", claude: 7, codex: 7).topProvider == .claude)
    #expect(share("c").topProvider == nil)
    #expect(ProjectShare(project: "d", fraction: 0, tokensByProvider: [:]).topProvider == nil)
}

/// Same shape as the app's preview state (PreviewData is in the app target, which is not testable): shares carrying
/// real per-provider tokens survive a projection with every provider visible.
@Test func previewShapedProjectsKeepThreeWhenAllVisible() {
    let base = consoleState([])
    let state = DashboardState(
        limits: base.limits, sessions: [], waitingCount: 0, workingCount: 0, daily: [], todayTotal: 0,
        topProjectsToday: [
            ProjectShare(project: "a", fraction: 0.38, tokensByProvider: [.claude: 26, .codex: 12]),
            ProjectShare(project: "b", fraction: 0.22, tokensByProvider: [.claude: 22]),
            ProjectShare(project: "c", fraction: 0.17, tokensByProvider: [.claude: 7, .codex: 10]),
        ]
    )
    let projected = VisibleProjection.project(state, visible: Set(Provider.allCases)).topProjectsToday
    #expect(projected.map(\.project) == ["a", "b", "c"])
}

@Test func hiddenProviderDropsRequests() {
    let claude = RequestText(provider: .claude, sessionId: "a", observedAt: consoleT0, kind: .permission, text: "ls")
    let codex = RequestText(provider: .codex, sessionId: "c", observedAt: consoleT0, kind: .question)
    let state = mixed.withRequests([claude.sessionKey: claude, codex.sessionKey: codex])

    #expect(VisibleProjection.project(state, visible: [.claude]).requests == [claude.sessionKey: claude])
    #expect(VisibleProjection.project(state, visible: [.codex]).requests == [codex.sessionKey: codex])
    #expect(VisibleProjection.project(state, visible: []).requests.isEmpty)
    #expect(VisibleProjection.project(state, visible: Set(Provider.allCases)) == state)
}

@Test func projectionKeepsSessionTokensOfVisibleProvidersOnly() {
    let state = DashboardState(
        limits: [:], sessions: [], daily: [], todayTotal: 0, topProjectsToday: [],
        sessionTokensToday: ["claude:a": 5, "codex:b": 7])
    #expect(VisibleProjection.project(state, visible: [.codex]).sessionTokensToday == ["codex:b": 7])
    #expect(VisibleProjection.project(state, visible: Set(Provider.allCases)).sessionTokensToday == state.sessionTokensToday)
}

@Test func hiddenProviderLosesItsBurn() {
    let burn = QuotaBurn(current: 4, buckets: [])
    let withBurn = mixed.withBurn([.claude: [.fiveHour: burn], .codex: [.weekly: burn]])
    let projected = VisibleProjection.project(withBurn, visible: [.claude])
    #expect(projected.burn == [.claude: [.fiveHour: burn]])
}
