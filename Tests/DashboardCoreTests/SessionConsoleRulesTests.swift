import Foundation
import Testing
@testable import DashboardCore

private let t0 = consoleT0

private func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

private func ids(_ sessions: [SessionSnapshot]) -> [String] { sessions.map(\.sessionId) }

private func ended(_ snapshot: SessionSnapshot) -> SessionSnapshot {
    var copy = snapshot
    copy.liveness = .noProcess(since: t0)
    return copy
}

// MARK: - Status kind (Ruling R4: failed and unknown are not idle)

@Test func statusKindNamesEveryState() {
    #expect(SessionState.working(since: t0).statusKind == .working)
    #expect(SessionState.waiting(.permission, since: t0).statusKind == .awaitingApproval)
    #expect(SessionState.waiting(.sandbox, since: t0).statusKind == .awaitingApproval)
    #expect(SessionState.waiting(.question, since: t0).statusKind == .awaitingAnswer)
    #expect(SessionState.waiting(.dialog, since: t0).statusKind == .awaitingAnswer)
    #expect(SessionState.ready(since: t0).statusKind == .ready)
    #expect(SessionState.idle(since: t0).statusKind == .idle)
    #expect(SessionState.failed(since: t0).statusKind == .failed)
    #expect(SessionState.unknown(since: t0).statusKind == .unknown)
}

@Test func onlyRequestsPulse() {
    let pulsing = SessionStatusKind.allCases.filter(\.isRequest)
    #expect(pulsing == [.awaitingAnswer, .awaitingApproval])
}

// MARK: - Groups and order

@Test func groupsFollowRequestsReadyWorkingThenInactive() {
    let sessions = [
        session(.claude, "idle", .idle(since: at(1))),
        session(.codex, "work-old", .working(since: at(0))),
        session(.claude, "wait-new", .waiting(.question, since: at(5))),
        session(.claude, "failed", .failed(since: at(2))),
        session(.claude, "ready", .ready(since: at(3))),
        session(.claude, "work-new", .working(since: at(4))),
        session(.codex, "wait-old", .waiting(.permission, since: at(1))),
        session(.claude, "unknown", .unknown(since: at(3))),
    ]
    let groups = SessionGroups.make(sessions, now: at(60))
    #expect(ids(groups.requests) == ["wait-old", "wait-new"])
    #expect(ids(groups.ready) == ["ready"])
    #expect(ids(groups.working) == ["work-new", "work-old"])
    #expect(ids(groups.inactive) == ["unknown", "failed", "idle"])
    #expect(ids(groups.active) == ["wait-old", "wait-new", "ready", "work-new", "work-old"])
}

/// The "background task" tag: a Bash command still running while the session is not working, its process alive.
@Test func backgroundCommandTagShowsOnlyWhileTheSessionIsNotWorking() {
    func flagged(_ state: SessionState) -> SessionSnapshot {
        var snapshot = session(.claude, "s", state)
        snapshot.runsBackgroundCommand = true
        return snapshot
    }
    #expect(flagged(.ready(since: at(0))).showsBackgroundCommand)
    #expect(flagged(.waiting(.question, since: at(0))).showsBackgroundCommand)
    #expect(flagged(.idle(since: at(0))).showsBackgroundCommand)
    #expect(!flagged(.working(since: at(0))).showsBackgroundCommand)
    #expect(!ended(flagged(.ready(since: at(0)))).showsBackgroundCommand)
    #expect(!session(.claude, "s", .ready(since: at(0))).showsBackgroundCommand)
}

/// Views saved before the flag existed decode without it.
@Test func snapshotSavedBeforeTheBackgroundFlagDecodes() throws {
    let saved = try JSONEncoder().encode(session(.claude, "s", .idle(since: at(0))))
    var object = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
    object.removeValue(forKey: "runsBackgroundCommand")
    let decoded = try JSONDecoder().decode(SessionSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(!decoded.showsBackgroundCommand)
}

@Test func endedProcessesJoinTheInactiveGroupWhateverTheirState() {
    let gone = ended(session(.claude, "gone", .ready(since: at(1))))
    let groups = SessionGroups.make([gone, session(.claude, "ready", .ready(since: at(0)))], now: at(60))
    #expect(ids(groups.ready) == ["ready"])
    #expect(ids(groups.inactive) == ["gone"])
    #expect(gone.hasEndedProcess)
}

/// Ruling R3: the zone header counts requests, ready answers and working sessions; the group header counts its rows
/// and names errors and unknown states, so a collapsed group never hides them.
@Test func headerCountsIncludeReadyAndTheGroupNamesErrors() {
    let groups = SessionGroups.make([
        session(.claude, "w", .waiting(.permission, since: t0)),
        session(.claude, "r1", .ready(since: t0)),
        session(.claude, "r2", .ready(since: t0)),
        session(.claude, "k", .working(since: t0)),
        session(.claude, "f", .failed(since: t0)),
        session(.claude, "u", .unknown(since: t0)),
        session(.claude, "i", .idle(since: t0)),
    ], now: t0.addingTimeInterval(AppConstants.readyPriorityWindow + 1))
    #expect(groups.headerCounts == [SessionCount(.waiting, 1), SessionCount(.ready, 2), SessionCount(.working, 1)])
    #expect(groups.inactiveCounts == [SessionCount(.failed, 1), SessionCount(.unknown, 1)])
    #expect(groups.inactive.count == 3)
}

@Test func headerCountsKeepWaitingAndWorkingAndDropEmptyExtras() {
    let groups = SessionGroups.make([session(.claude, "i", .idle(since: t0))], now: t0)
    #expect(groups.headerCounts == [SessionCount(.waiting, 0), SessionCount(.working, 0)])
    #expect(groups.inactiveCounts.isEmpty)
    #expect(!groups.isEmpty)
    #expect(SessionGroups.make([], now: t0).isEmpty)
}

@Test func recentFailureGoesToErrorsGroup() {
    let now = at(60)
    let groups = SessionGroups.make([
        session(.claude, "new", .failed(since: now.addingTimeInterval(-599))),
        session(.claude, "old", .failed(since: now.addingTimeInterval(-601))),
        session(.claude, "wait", .waiting(.question, since: at(0))),
        session(.claude, "r", .ready(since: at(1))),
    ], now: now)
    #expect(ids(groups.errors) == ["new"])
    #expect(ids(groups.inactive) == ["old"])
    #expect(ids(groups.active) == ["wait", "new", "r"])
    #expect(groups.headerCounts == [SessionCount(.waiting, 1), SessionCount(.failed, 1), SessionCount(.ready, 1), SessionCount(.working, 0)])
    #expect(groups.inactiveCounts == [SessionCount(.failed, 1)])
}

@Test func inactiveCountsCountOnlyFailuresThatStayedInactive() {
    let now = at(60)
    let groups = SessionGroups.make([
        session(.claude, "new", .failed(since: now.addingTimeInterval(-10))),
        session(.claude, "old", .failed(since: now.addingTimeInterval(-3600))),
    ], now: now)
    #expect(groups.inactiveCounts == [SessionCount(.failed, 1)])
    #expect(ids(groups.inactive) == ["old"])
}

// MARK: - Row facts

@Test func timeInStateSaysWhenTheWaitWasOnlyObserved() {
    var observed = session(.claude, "o", .waiting(.permission, since: at(0)))
    observed.waitObservedOnly = true
    #expect(observed.timeInState(now: at(6)) == .observedWaiting("6m"))
    #expect(session(.claude, "w", .waiting(.question, since: at(0))).timeInState(now: at(6)) == .inState("6m"))
    // A flag left on a session that is no longer waiting says nothing.
    var working = session(.claude, "k", .working(since: at(0)))
    working.waitObservedOnly = true
    #expect(working.timeInState(now: at(65)) == .inState("1h 5m"))
}

/// L2, M4: the provider's session name, then the project folder, then a short fallback ("Conversation" and the last
/// six hex digits of the id, dashes removed), never the raw id.
@Test func titlePrefersNameThenProjectThenShortFallback() {
    var snapshot = SessionSnapshot(
        provider: .antigravity, sessionId: "9f3c2a71-0b4e-4d2a-8c1f-5e6d7a8b9c0d", project: "repo",
        state: .idle(since: t0), lastAction: nil, name: "fix login"
    )
    #expect(snapshot.title == "fix login")
    snapshot.name = " "
    #expect(snapshot.title == "repo")
    snapshot.name = nil
    #expect(snapshot.title == "repo")
    snapshot.project = ""
    #expect(snapshot.title == "Conversation 8b9c0d")
    // Dashes are skipped: the last six hex digits, whatever the id's layout.
    let short = SessionSnapshot(provider: .codex, sessionId: "0a-1b-2c-3d", project: " ", state: .idle(since: t0), lastAction: nil)
    #expect(short.title == "Conversation 1b2c3d")
    // An id without hex digits is shown as it is.
    let odd = SessionSnapshot(provider: .claude, sessionId: "zz", project: "", state: .idle(since: t0), lastAction: nil)
    #expect(odd.title == "zz")
}

@Test func requestToolIsTheToolOfAPermissionOnly() {
    var permission = session(.claude, "p", .waiting(.permission, since: t0))
    permission.lastAction = "Bash"
    #expect(permission.requestTool == "Bash")
    permission.lastAction = "  "
    #expect(permission.requestTool == nil)
    // A question's last action is the tool before it, not the question: the text is in the app.
    var question = session(.claude, "q", .waiting(.question, since: t0))
    question.lastAction = "Read"
    #expect(question.requestTool == nil)
    var working = session(.claude, "k", .working(since: t0))
    working.lastAction = "Bash"
    #expect(working.requestTool == nil)
}

@Test func livePIDNeedsALiveOrUnknownProcess() {
    var snapshot = session(.claude, "a", .working(since: t0))
    #expect(snapshot.livePID == nil)
    snapshot.pid = 4242
    #expect(snapshot.livePID == 4242)
    snapshot.pid = nil
    snapshot.liveness = .processAlive(pid: 777, startedAt: t0)
    #expect(snapshot.livePID == 777)
    #expect(snapshot.processStartedAt == t0)
    snapshot.pid = 777
    snapshot.liveness = .noProcess(since: t0)
    #expect(snapshot.livePID == nil, "the process is gone: no pid to show")
    #expect(snapshot.processStartedAt == nil)
}
