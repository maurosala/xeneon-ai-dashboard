import Foundation
import Testing
@testable import DashboardCore

private let now = consoleT0
private func ago(_ seconds: Double) -> Date { now.addingTimeInterval(-seconds) }
private func level(_ state: SessionState) -> PriorityLevel {
    SupervisionPriority.level(of: session(.claude, "s", state), now: now)
}
private func pick(_ sessions: [SessionSnapshot], shown: String? = nil, at date: Date = now) -> String? {
    SupervisionPriority.candidate(in: sessions, shown: shown.map { "claude:\($0)" }, now: date)?.sessionId
}

// MARK: - Levels

@Test func waitingIsRequest() {
    for reason in [WaitReason.permission, .question, .dialog, .sandbox] {
        #expect(level(.waiting(reason, since: ago(5000))) == .request)
    }
}

@Test func windowBoundaryIsExclusive() {
    #expect(level(.failed(since: ago(600))) == .inactive)
    #expect(level(.ready(since: ago(600))) == .inactive)
}

@Test func recentFailureIsError() {
    #expect(level(.failed(since: ago(599))) == .error)
    #expect(level(.failed(since: ago(601))) == .inactive)
}

@Test func readyWithinWindowIsReady() {
    #expect(level(.ready(since: ago(599))) == .ready)
    #expect(level(.ready(since: ago(601))) == .inactive)
}

@Test func endedProcessIsEnded() {
    let states: [SessionState] = [
        .waiting(.permission, since: now), .working(since: now), .ready(since: now),
        .idle(since: now), .failed(since: now), .unknown(since: now),
    ]
    for state in states {
        var gone = session(.claude, "g", state)
        gone.liveness = .noProcess(since: now)
        #expect(SupervisionPriority.level(of: gone, now: now) == .ended)
    }
}

@Test func unknownStaysInactive() {
    #expect(level(.unknown(since: now)) == .inactive)
    #expect(level(.idle(since: now)) == .inactive)
    #expect(level(.working(since: now)) == .working)
}

// MARK: - Candidate

@Test func requestOldestFirst() {
    let older = session(.claude, "a", .waiting(.permission, since: ago(300)))
    let newer = session(.codex, "b", .waiting(.question, since: ago(100)))
    #expect(SupervisionPriority.candidate(in: [newer, older], shown: newer.id, now: now)?.id == older.id)
    let resolved = session(.claude, "a", .working(since: ago(1)))
    #expect(SupervisionPriority.candidate(in: [newer, resolved], shown: older.id, now: now)?.id == newer.id)
}

@Test func codexApprovalBeatsClaudeWorking() {
    let work = session(.claude, "w", .working(since: ago(5)))
    let approval = session(.codex, "c", .waiting(.permission, since: ago(50)))
    #expect(SupervisionPriority.candidate(in: [work, approval], shown: work.id, now: now)?.id == approval.id)
}

@Test func readyLosesToWorkingAfterWindow() {
    let sessions = [
        session(.claude, "r", .ready(since: ago(540))),
        session(.claude, "w", .working(since: ago(30))),
    ]
    #expect(pick(sessions) == "r")
    #expect(pick(sessions, at: now.addingTimeInterval(120)) == "w")
}

@Test func readyMostRecentFirst() {
    let sessions = [
        session(.claude, "old", .ready(since: ago(300))),
        session(.claude, "new", .ready(since: ago(60))),
    ]
    #expect(pick(sessions) == "new")
}

@Test func workingStaysOnShown() {
    let sessions = [
        session(.claude, "old", .working(since: ago(300))),
        session(.claude, "new", .working(since: ago(60))),
    ]
    #expect(pick(sessions, shown: "old") == "old")
    #expect(pick(sessions, shown: nil) == "new")
}

@Test func toolChangeNeverSwitches() {
    var sessions = [
        session(.claude, "a", .working(since: ago(300))),
        session(.claude, "b", .working(since: ago(60))),
    ]
    let before = pick(sessions, shown: "a")
    sessions[0].lastAction = "Bash"
    sessions[1].lastAction = "Read"
    #expect(pick(sessions, shown: "a") == before)
    sessions[0].lastAction = "Edit"
    #expect(pick(sessions, shown: "a") == before)
    #expect(pick(sessions) == "b")
}

@Test func errorStaysOnShown() {
    let sessions = [
        session(.claude, "old", .failed(since: ago(300))),
        session(.claude, "new", .failed(since: ago(60))),
    ]
    #expect(pick(sessions, shown: "new") == "new")
    #expect(pick(sessions) == "old")
}

@Test func nothingActiveGivesNil() {
    var gone = session(.claude, "g", .working(since: now))
    gone.liveness = .noProcess(since: now)
    let sessions = [
        session(.claude, "i", .idle(since: now)), session(.claude, "u", .unknown(since: now)),
        session(.claude, "r", .ready(since: ago(3600))), gone,
    ]
    #expect(pick(sessions) == nil)
}

@Test func mostUrgentPrefersRequestsAndErrors() {
    let request = session(.claude, "req", .waiting(.question, since: ago(10)))
    let ready = session(.claude, "rdy", .ready(since: ago(5)))
    let error = session(.claude, "err", .failed(since: ago(20)))
    let work = session(.claude, "wrk", .working(since: ago(5)))
    #expect(SupervisionPriority.mostUrgent(in: [ready, request], now: now)?.id == request.id)
    #expect(SupervisionPriority.mostUrgent(in: [work, error], now: now)?.id == error.id)
    #expect(SupervisionPriority.mostUrgent(in: [work], now: now)?.id == work.id)
    #expect(SupervisionPriority.mostUrgent(in: [session(.claude, "i", .idle(since: now))], now: now) == nil)
}

// MARK: - Stability across levels and ties

@Test func readyStaysOnShown() {
    let sessions = [
        session(.claude, "old", .ready(since: ago(300))),
        session(.claude, "new", .ready(since: ago(60))),
    ]
    #expect(pick(sessions, shown: "old") == "old")
}

@Test func shownAtWorseLevelLosesToBetterOne() {
    let working = session(.claude, "w", .working(since: ago(30)))
    let ready = session(.claude, "r", .ready(since: ago(60)))
    let error = session(.claude, "e", .failed(since: ago(60)))
    #expect(pick([working, ready], shown: "w") == "r")
    #expect(pick([ready, error], shown: "r") == "e")
}

@Test func tiesBreakByIdWhateverTheInputOrder() {
    let kinds: [(String, SessionState)] = [
        ("request", .waiting(.question, since: ago(60))), ("error", .failed(since: ago(60))),
        ("ready", .ready(since: ago(60))), ("working", .working(since: ago(60))),
    ]
    for (_, state) in kinds {
        let sessions = ["b", "a", "c"].map { session(.claude, $0, state) }
        #expect(pick(sessions) == "a")
        #expect(pick(sessions.reversed()) == "a")
        #expect(SupervisionPriority.mostUrgent(in: sessions.reversed(), now: now).map(\.sessionId) == "a")
    }
}
