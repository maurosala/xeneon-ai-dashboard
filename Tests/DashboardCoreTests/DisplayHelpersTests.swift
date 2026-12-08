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
