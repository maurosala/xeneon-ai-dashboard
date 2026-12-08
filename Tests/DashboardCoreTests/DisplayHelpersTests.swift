import Foundation
import Testing
@testable import DashboardCore

private let since = Date(timeIntervalSince1970: 1_000)

@Test func sessionStateExposesSinceAndWaiting() {
    #expect(SessionState.waiting(.question, since: since).since == since)
    #expect(SessionState.working(since: since).since == since)
    #expect(SessionState.idle(since: since).since == since)
    #expect(SessionState.ready(since: since).isReady)
    #expect(!SessionState.working(since: since).isWaiting)
    #expect(SessionState.idle(since: since).isIdle)
    #expect(!SessionState.working(since: since).isIdle)
}

@Test func sessionFilterSplitsWaitingFromTheRest() {
    let waiting = SessionState.waiting(.permission, since: since)
    let working = SessionState.working(since: since)
    let idle = SessionState.idle(since: since)
    #expect([waiting, working, idle].allSatisfy(SessionFilter.all.includes))
    #expect(SessionFilter.waiting.includes(waiting))
    #expect(!SessionFilter.waiting.includes(working))
    #expect(!SessionFilter.notWaiting.includes(waiting))
    #expect(SessionFilter.notWaiting.includes(working))
    #expect(SessionFilter.notWaiting.includes(idle))
}
