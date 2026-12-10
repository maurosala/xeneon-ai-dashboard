import Foundation
import Testing
@testable import DashboardCore

private let all = Set(Provider.allCases)
private let now = consoleT0

private func content(
    _ mode: DetailMode, _ sessions: [SessionSnapshot], visible: Set<Provider> = all, shown: String? = nil,
    supervisionEnabled: Bool = true
) -> (content: DetailContent, mode: DetailMode) {
    let projected = VisibleProjection.project(consoleState(sessions), visible: visible)
    return DetailSelection.resolve(
        mode: mode, state: projected, visible: visible, shown: shown, now: now, supervisionEnabled: supervisionEnabled
    )
}

private func mostUrgent(
    _ sessions: [SessionSnapshot], visible: Set<Provider> = all, supervisionEnabled: Bool
) -> DetailMode {
    let projected = VisibleProjection.project(consoleState(sessions), visible: visible)
    return DetailSelection.afterShowMostUrgent(
        state: projected, visible: visible, now: now, supervisionEnabled: supervisionEnabled
    )
}

private func selectedID(_ result: (content: DetailContent, mode: DetailMode)) -> String? {
    if case .session(let s) = result.content { s.sessionId } else { nil }
}

@Test func zeroVisibleGivesNoProviders() {
    let result = content(.follow, [session(.claude, "a", .working(since: consoleT0))], visible: [])
    #expect(result.content == .noProviders)
    #expect(content(.statistics, [], visible: []).content == .noProviders)
}

@Test func followPicksOldestWaitingThenRecentWorkingThenOverview() {
    let old = consoleT0, newer = consoleT0.addingTimeInterval(60)
    let sessions = [
        session(.claude, "w-new", .waiting(.permission, since: newer)),
        session(.codex, "w-old", .waiting(.question, since: old)),
        session(.claude, "work-old", .working(since: old)),
        session(.claude, "work-new", .working(since: newer)),
    ]
    #expect(selectedID(content(.follow, sessions)) == "w-old")
    #expect(selectedID(content(.follow, Array(sessions.dropFirst(2)))) == "work-new")
    #expect(content(.follow, [session(.claude, "i", .idle(since: old))]).content == .overview)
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

@Test func statisticsUnchanged() {
    let urgent = session(.claude, "urgent", .waiting(.permission, since: consoleT0))
    let stuck = content(.statistics, [urgent])
    #expect(stuck.content == .statistics)
    #expect(stuck.mode == .statistics)
    #expect(selectedID(content(.follow, [urgent])) == "urgent")
    #expect(selectedID(content(.pinned(sessionID: urgent.id), [urgent])) == "urgent")
    #expect(content(.statistics, [], supervisionEnabled: false).mode == .statistics, "the preference never moves it")
}

@Test func secondTapStillUnpins() {
    let pinned = DetailMode.pinned(sessionID: "claude:a")
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: pinned, isDetailShown: true) == .follow)
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: .follow, isDetailShown: true) == pinned)
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: .statistics, isDetailShown: true) == pinned)
    #expect(DetailSelection.mode(afterTapping: "claude:a", current: .overview, isDetailShown: true) == pinned)
    #expect(
        DetailSelection.mode(afterTapping: "claude:b", current: pinned, isDetailShown: true)
            == .pinned(sessionID: "claude:b")
    )
    #expect(
        DetailSelection.mode(afterTapping: "claude:a", current: pinned, isDetailShown: false) == pinned,
        "the detail is hidden: the tap only opens it again"
    )
}

// MARK: - AUTO / MANUAL (spec tests A, B, C)

@Test func autoFollowsCandidate() {
    let claude = session(.claude, "work", .working(since: now.addingTimeInterval(-120)))
    #expect(selectedID(content(.follow, [claude])) == "work")
    let codex = session(.codex, "ask", .waiting(.permission, since: now))
    let result = content(.follow, [claude, codex], shown: claude.id)
    #expect(selectedID(result) == "ask", "test A: the request takes the panel from the shown working session")
    #expect(result.mode == .follow)
}

@Test func autoKeepsShownWithinItsLevel() {
    let older = session(.claude, "older", .working(since: now.addingTimeInterval(-300)))
    let newer = session(.codex, "newer", .working(since: now.addingTimeInterval(-60)))
    #expect(selectedID(content(.follow, [older, newer])) == "newer")
    #expect(selectedID(content(.follow, [older, newer], shown: older.id)) == "older", "P3 stays on the shown session")
}

@Test func manualKeepsPinnedWhenRequestArrives() {
    let claude = session(.claude, "work", .working(since: now.addingTimeInterval(-120)))
    let pinned = DetailMode.pinned(sessionID: claude.id)
    #expect(selectedID(content(pinned, [claude], shown: claude.id)) == "work")
    let antigravity = session(.antigravity, "ask", .waiting(.question, since: now))
    let result = content(pinned, [claude, antigravity], shown: claude.id)
    #expect(selectedID(result) == "work", "test B: the panel stays on the chosen session")
    #expect(result.mode == pinned)
}

@Test func showMostUrgentReturnsToAuto() {
    let claude = session(.claude, "work", .working(since: now.addingTimeInterval(-120)))
    let antigravity = session(.antigravity, "ask", .waiting(.question, since: now))
    let mode = mostUrgent([claude, antigravity], supervisionEnabled: true)
    #expect(mode == .follow, "test C: the button re-enables AUTO")
    let result = content(mode, [claude, antigravity], shown: claude.id)
    #expect(selectedID(result) == "ask")
    #expect(result.mode == .follow)
}

@Test func autoWithoutCandidateShowsOverview() {
    let idle = session(.claude, "idle", .idle(since: now))
    let oldReady = session(.codex, "old", .ready(since: now.addingTimeInterval(-AppConstants.readyPriorityWindow)))
    for sessions in [[], [idle], [idle, oldReady]] {
        let result = content(.follow, sessions)
        #expect(result.content == .overview)
        #expect(result.mode == .follow, "AUTO stays on: a new candidate is picked up by the next resolve")
    }
    #expect(DetailContent.overview.kind == .overview)
}

@Test func preferenceOffNeverEnablesAuto() {
    let request = session(.codex, "ask", .waiting(.permission, since: now))
    let work = session(.claude, "work", .working(since: now))
    // 1. The app starts on the summary.
    let start = DetailSelection.initialMode(supervisionEnabled: false)
    #expect(start == .overview)
    #expect(DetailSelection.initialMode(supervisionEnabled: true) == .follow)
    let atStart = content(start, [request, work], supervisionEnabled: false)
    #expect(atStart.content == .overview, "a request does not take the summary")
    #expect(atStart.mode == .overview)
    // 2. The button pins the most urgent request; AUTO stays off.
    let pinned = mostUrgent([work, request], supervisionEnabled: false)
    #expect(pinned == .pinned(sessionID: request.id))
    // 3. The pinned request vanishes: back to the summary, not to AUTO.
    let vanished = content(pinned, [work], supervisionEnabled: false)
    #expect(vanished.content == .overview)
    #expect(vanished.mode == .overview)
    // 4. Nothing to show: the button gives the summary.
    #expect(mostUrgent([session(.claude, "idle", .idle(since: now))], supervisionEnabled: false) == .overview)
    // A return to following (second tap, closing the overlay) stays on the summary too.
    let unpinned = content(.follow, [request, work], supervisionEnabled: false)
    #expect(unpinned.content == .overview)
    #expect(unpinned.mode == .overview)
    #expect(content(.pinned(sessionID: "claude:gone"), [], visible: [], supervisionEnabled: false).mode == .overview)
}

@Test func showMostUrgentIgnoresHiddenProvider() {
    let hidden = session(.codex, "hidden", .waiting(.permission, since: now.addingTimeInterval(-300)))
    let shown = session(.claude, "shown", .waiting(.permission, since: now))
    let mode = mostUrgent([hidden, shown], visible: [.claude], supervisionEnabled: false)
    #expect(mode == .pinned(sessionID: shown.id))
    #expect(mostUrgent([hidden], visible: [.claude], supervisionEnabled: false) == .overview)
    #expect(mostUrgent([hidden], visible: [], supervisionEnabled: false) == .overview)
}

// MARK: - Header

@Test func headerAutoAndManual() {
    let pinned = DetailMode.pinned(sessionID: "claude:a")
    #expect(DetailHeader.make(mode: .follow, hasProviders: true, isAlerting: false) == .auto)
    #expect(DetailHeader.make(mode: .follow, hasProviders: true, isAlerting: true) == .auto)
    #expect(DetailHeader.make(mode: pinned, hasProviders: true, isAlerting: true) == .manual(isAlerting: true))
    #expect(DetailHeader.make(mode: pinned, hasProviders: true, isAlerting: false) == .manual(isAlerting: false))
    #expect(DetailHeader.make(mode: .overview, hasProviders: true, isAlerting: false) == .manual(isAlerting: false))
    #expect(DetailHeader.make(mode: .statistics, hasProviders: true, isAlerting: true) == .hidden)
    for mode in [DetailMode.follow, pinned, .overview, .statistics] {
        #expect(DetailHeader.make(mode: mode, hasProviders: false, isAlerting: true) == .hidden)
    }
}
