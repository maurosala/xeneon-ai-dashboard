import Foundation
import Testing
@testable import DashboardCore

@Suite struct SessionEventFilterTests {
    private let now = Date(timeIntervalSince1970: 1_796_715_700)

    private func event(_ id: String, ago interval: TimeInterval) -> SessionEvent {
        SessionEvent(provider: .claude, sessionId: id, project: "p", timestamp: now.addingTimeInterval(-interval), kind: .stopped)
    }

    @Test func dropsEventsOlderThanTheRecentWindow() {
        let events = [
            event("old", ago: AppConstants.recentSessionWindow + 1),
            event("edge", ago: AppConstants.recentSessionWindow),
            event("new", ago: 60),
        ]
        #expect(SessionEventFilter.recent(events, now: now).map(\.sessionId) == ["edge", "new"])
    }

    @Test func keepsOrderAndFutureEvents() {
        let events = [event("b", ago: 10), event("a", ago: -5)]
        #expect(SessionEventFilter.recent(events, now: now) == events)
    }
}
