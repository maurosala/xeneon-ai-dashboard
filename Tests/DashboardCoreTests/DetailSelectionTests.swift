import Foundation
import Testing
@testable import DashboardCore

private let all = Set(Provider.allCases)

private func content(_ mode: DetailMode, _ sessions: [SessionSnapshot], visible: Set<Provider> = all) -> (content: DetailContent, mode: DetailMode) {
    let projected = VisibleProjection.project(consoleState(sessions), visible: visible)
    return DetailSelection.resolve(mode: mode, state: projected, visible: visible)
}

private func selectedID(_ result: (content: DetailContent, mode: DetailMode)) -> String? {
    if case .session(let s) = result.content { s.sessionId } else { nil }
}

@Test func zeroVisibleGivesNoProviders() {
    let result = content(.follow, [session(.claude, "a", .working(since: consoleT0))], visible: [])
    #expect(result.content == .noProviders)
    #expect(content(.statistics, [], visible: []).content == .noProviders)
}

@Test func followPicksOldestWaitingThenRecentWorkingThenStats() {
    let old = consoleT0, newer = consoleT0.addingTimeInterval(60)
    let sessions = [
        session(.claude, "w-new", .waiting(.permission, since: newer)),
        session(.codex, "w-old", .waiting(.question, since: old)),
        session(.claude, "work-old", .working(since: old)),
        session(.claude, "work-new", .working(since: newer)),
    ]
    #expect(selectedID(content(.follow, sessions)) == "w-old")
    #expect(selectedID(content(.follow, Array(sessions.dropFirst(2)))) == "work-new")
    #expect(content(.follow, [session(.claude, "i", .idle(since: old))]).content == .statistics)
    #expect(content(.follow, []).content == .statistics)
}

@Test func pinnedSurvivesReorderAndNewRows() {
    let pinned = session(.claude, "pin", .idle(since: consoleT0))
    let urgent = session(.codex, "urgent", .waiting(.permission, since: consoleT0))
    let result = content(.pinned(sessionID: pinned.id), [urgent, pinned])
    #expect(selectedID(result) == "pin")
    #expect(result.mode == .pinned(sessionID: pinned.id))
}

@Test func pinnedOnHiddenProviderFallsBackToFollow() {
    let pinned = session(.codex, "pin", .idle(since: consoleT0))
    let work = session(.claude, "work", .working(since: consoleT0))
    let result = content(.pinned(sessionID: pinned.id), [pinned, work], visible: [.claude])
    #expect(selectedID(result) == "work")
    #expect(result.mode == .follow)
}

@Test func pinnedSessionGoneFallsBackToFollow() {
    let result = content(.pinned(sessionID: "claude:gone"), [session(.claude, "work", .working(since: consoleT0))])
    #expect(selectedID(result) == "work")
    #expect(result.mode == .follow)
}

@Test func statisticsModeStaysUntilRowTapOrFollow() {
    let urgent = session(.claude, "urgent", .waiting(.permission, since: consoleT0))
    let stuck = content(.statistics, [urgent])
    #expect(stuck.content == .statistics)
    #expect(stuck.mode == .statistics)
    #expect(selectedID(content(.follow, [urgent])) == "urgent")
    #expect(selectedID(content(.pinned(sessionID: urgent.id), [urgent])) == "urgent")
}

@Test func tappingThePinnedRowAgainReturnsToFollowing() {
    let pinned = DetailMode.pinned(sessionID: "claude:a")
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: pinned, isDetailShown: true) == .follow)
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: .follow, isDetailShown: true) == pinned)
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: .statistics, isDetailShown: true) == pinned)
    #expect(
        DetailSelection.mode(afterTapping: "claude:b", current: pinned, isDetailShown: true)
            == .pinned(sessionID: "claude:b")
    )
    #expect(
        DetailSelection.mode(afterTapping: "claude:a", current: pinned, isDetailShown: false) == pinned,
        "the detail is hidden: the tap only opens it again"
    )
}
