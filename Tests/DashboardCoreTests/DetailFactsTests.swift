import Foundation
import Testing
@testable import DashboardCore

private func event(_ id: String, _ kind: ActivityKind, _ secondsAgo: TimeInterval) -> ActivityEvent {
    ActivityEvent(
        at: consoleT0.addingTimeInterval(-secondsAgo), provider: .claude, sessionKey: "claude:\(id)", project: id,
        kind: kind, source: .hooks
    )
}

private func failureText(_ id: String, _ kind: StopFailureKind?) -> RequestText {
    RequestText(provider: .claude, sessionId: id, observedAt: consoleT0, kind: .failure, failure: kind)
}

@Suite struct DetailFactsTests {
    /// RECENT ACTIVITY of a session: only its events, newest first, at most `detailRecentEventCount`.
    @Test func sessionActivityIsItsLatestEvents() {
        let mine = (0..<7).map { event("a", .toolChanged("Tool\($0)"), TimeInterval($0 * 10)) }
        let other = event("b", .answerReady, 5)
        let state = consoleState([]).withActivity(Array(mine.prefix(1)) + [other] + Array(mine.dropFirst()))
        let recent = state.recentActivity(of: "claude:a")
        #expect(recent == Array(mine.prefix(AppConstants.detailRecentEventCount)))
        #expect(state.recentActivity(of: "claude:none").isEmpty)
    }

    /// The overview: counts as the list groups them (ended sessions out), the latest events of everyone.
    @Test func overviewCountsAndLatestEvents() {
        let ended = SessionSnapshot(
            provider: .claude, sessionId: "e", project: "p", state: .idle(since: consoleT0), lastAction: nil,
            liveness: .noProcess(since: consoleT0)
        )
        let sessions = [
            session(.claude, "w1", .working(since: consoleT0)),
            session(.codex, "w2", .working(since: consoleT0)),
            session(.claude, "r", .ready(since: consoleT0)),
            session(.claude, "i", .idle(since: consoleT0)),
            session(
                .claude, "old", .failed(since: consoleT0.addingTimeInterval(-AppConstants.readyPriorityWindow - 1))
            ),
            session(.claude, "q", .waiting(.question, since: consoleT0)),
            ended,
        ]
        let events = (0..<8).map { event("w1", .toolChanged("T\($0)"), TimeInterval($0)) }
        let overview = SystemOverview.make(consoleState(sessions).withActivity(events), now: consoleT0)
        #expect(overview.working == 2)
        #expect(overview.ready == 1)
        #expect(overview.inactive == 2)
        #expect(overview.recent == Array(events.prefix(AppConstants.detailRecentEventCount)))
    }

    /// Problems: every status a card words, plus failing reads; ready, off, API accounts and no status are fine.
    @Test func integrationProblemsInProviderOrder() {
        let problems = IntegrationProblem.list([
            .antigravity: .notInstalled, .claude: .transientError("timeout"), .codex: .loginRequired,
        ])
        #expect(problems == [
            IntegrationProblem(provider: .claude, kind: .readFailed("timeout")),
            IntegrationProblem(provider: .codex, kind: .status(.loginRequired)),
            IntegrationProblem(provider: .antigravity, kind: .status(.notInstalled)),
        ])
        let fine: [Provider: IntegrationStatus] = [.claude: .ready, .codex: .disabled, .antigravity: .quotaNotApplicable]
        #expect(IntegrationProblem.list(fine).isEmpty)
        #expect(IntegrationProblem.list([.claude: .needsSetup]) == [
            IntegrationProblem(provider: .claude, kind: .status(.needsSetup)),
        ])
        #expect(IntegrationProblem.list([.claude: .unsupportedVersion]).count == 1)
        #expect(IntegrationProblem.list([:]).isEmpty)
    }

    /// The failure category: the relay's first, else the session's latest failure in the stream, never an older one.
    @Test func failureKindFromRequestThenLatestStreamFailure() {
        let events = [
            event("a", .failed(nil), 10),
            event("b", .failed(.billingError), 15),
            event("a", .failed(.rateLimit), 20),
        ]
        let state = consoleState([]).withActivity(events)
        #expect(state.failureKind(of: "claude:a") == nil)
        #expect(state.failureKind(of: "claude:b") == .billingError)
        #expect(state.failureKind(of: "claude:c") == nil)
        let withText = state.withRequests(["claude:a": failureText("a", .serverError)])
        #expect(withText.failureKind(of: "claude:a") == .serverError)
    }
}
