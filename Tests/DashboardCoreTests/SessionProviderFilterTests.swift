import Foundation
import Testing
@testable import DashboardCore

/// A quota card tap filters the session list to its provider: a second tap on the same card clears it, a tap on
/// another switches it; a provider hidden in Settings drops its filter.
struct SessionProviderFilterTests {
    @Test func tappingACardFiltersToItsProvider() {
        #expect(SessionProviderFilter.toggled(nil, tapping: .codex) == .codex)
    }

    @Test func tappingTheFilteredCardAgainClearsTheFilter() {
        #expect(SessionProviderFilter.toggled(.codex, tapping: .codex) == nil)
    }

    @Test func tappingAnotherCardSwitchesTheFilter() {
        #expect(SessionProviderFilter.toggled(.codex, tapping: .antigravity) == .antigravity)
    }

    @Test func aVisibleProviderKeepsItsFilter() {
        #expect(SessionProviderFilter.effective(.claude, visible: [.claude, .codex]) == .claude)
        #expect(SessionProviderFilter.effective(nil, visible: [.claude]) == nil)
    }

    @Test func aHiddenProviderDropsItsFilter() {
        #expect(SessionProviderFilter.effective(.antigravity, visible: [.claude, .codex]) == nil)
    }

    @Test func noFilterKeepsEverySession() {
        let sessions = [
            session(.claude, "a", .working(since: consoleT0)), session(.codex, "b", .idle(since: consoleT0)),
        ]
        #expect(SessionProviderFilter.sessions(sessions, filter: nil) == sessions)
    }

    @Test func aFilterKeepsOnlyItsProvidersSessionsInOrder() {
        let sessions = [
            session(.claude, "a", .working(since: consoleT0)), session(.codex, "b", .idle(since: consoleT0)),
            session(.claude, "c", .ready(since: consoleT0)), session(.antigravity, "d", .working(since: consoleT0)),
        ]
        #expect(SessionProviderFilter.sessions(sessions, filter: .claude).map(\.sessionId) == ["a", "c"])
        #expect(SessionProviderFilter.sessions(sessions, filter: .antigravity).map(\.sessionId) == ["d"])
    }
}
