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
    #expect(projected.topProjectsToday == mixed.topProjectsToday)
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
