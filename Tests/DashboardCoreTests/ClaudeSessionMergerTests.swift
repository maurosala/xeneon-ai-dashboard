import Foundation
import Testing
@testable import DashboardCore

struct ClaudeSessionMergerTests {
    private let now = Date(timeIntervalSince1970: 1_796_740_000)

    private func hook(_ state: SessionState, lastAction: String? = "Edit") -> SessionSnapshot {
        SessionSnapshot(provider: .claude, sessionId: "s", project: "hooked", state: state, lastAction: lastAction)
    }

    private func agents(_ state: SessionState) -> SessionSnapshot {
        SessionSnapshot(
            provider: .claude, sessionId: "s", project: "cwd-name", state: state, lastAction: nil,
            liveness: .processAlive(pid: 9, startedAt: now.addingTimeInterval(-3600)), name: "named", cwd: "/x/cwd-name", pid: 9
        )
    }

    private func merge(hook: SessionSnapshot, agents: SessionSnapshot) throws -> SessionSnapshot {
        let merged = ClaudeSessionMerger.merge(hook: [hook], agents: [agents], now: now)
        #expect(merged.count == 1)
        return try #require(merged.first)
    }

    private func expectAgentsIdentity(_ session: SessionSnapshot) {
        #expect(session.liveness == .processAlive(pid: 9, startedAt: now.addingTimeInterval(-3600)))
        #expect(session.name == "named")
        #expect(session.pid == 9)
        #expect(session.cwd == "/x/cwd-name")
        #expect(session.project == "hooked")
        #expect(session.lastAction == "Edit")
    }

    @Test func hookReadyRefinesAgentsIdle() throws {
        let readySince = now.addingTimeInterval(-300)
        let session = try merge(hook: hook(.ready(since: readySince)), agents: agents(.idle(since: now)))

        #expect(session.state == .ready(since: readySince))
        expectAgentsIdentity(session)
    }

    @Test func hookReadyStillExpiresAfterTheFinishedWaitExpiry() throws {
        let readySince = now.addingTimeInterval(-AppConstants.finishedWaitExpiry)
        let session = try merge(hook: hook(.ready(since: readySince)), agents: agents(.idle(since: now)))

        #expect(session.state == .idle(since: now))
    }

    @Test func hookReadyDoesNotRefineIdleOnAnEndedProcess() throws {
        var dead = agents(.idle(since: now))
        dead.liveness = .noProcess(since: now)

        let session = try merge(hook: hook(.ready(since: now.addingTimeInterval(-300))), agents: dead)

        #expect(session.state == .idle(since: now))
    }

    @Test func agentsUnknownDoesNotOverrideHookWaiting() throws {
        let waitSince = now.addingTimeInterval(-120)
        let session = try merge(
            hook: hook(.waiting(.permission, since: waitSince)), agents: agents(.unknown(since: now))
        )

        #expect(session.state == .waiting(.permission, since: waitSince))
        #expect(!session.waitObservedOnly)
        expectAgentsIdentity(session)
    }

    @Test func agentsWorkingOverridesHookReady() throws {
        let session = try merge(hook: hook(.ready(since: now.addingTimeInterval(-60))), agents: agents(.working(since: now)))

        #expect(session.state == .working(since: now))
        expectAgentsIdentity(session)
    }

    @Test func agentsIdleOverridesOtherHookStates() throws {
        let session = try merge(hook: hook(.working(since: now.addingTimeInterval(-60))), agents: agents(.idle(since: now)))

        #expect(session.state == .idle(since: now))
    }

    @Test func staleAgentsWaitYieldsToANewerHookState() throws {
        let lastRead = now.addingTimeInterval(-600)
        var stale = agents(.waiting(.permission, since: now.addingTimeInterval(-900)))
        stale.freshness = .stale(lastReceivedAt: lastRead)
        stale.waitObservedOnly = true

        let session = try merge(hook: hook(.working(since: lastRead.addingTimeInterval(1))), agents: stale)

        #expect(session.state == .working(since: lastRead.addingTimeInterval(1)))
        #expect(!session.waitObservedOnly)
        expectAgentsIdentity(session)
    }

    @Test func staleAgentsStateStandsOverAnOlderHookState() throws {
        let lastRead = now.addingTimeInterval(-600)
        var stale = agents(.working(since: now.addingTimeInterval(-900)))
        stale.freshness = .stale(lastReceivedAt: lastRead)

        let session = try merge(hook: hook(.idle(since: lastRead.addingTimeInterval(-1))), agents: stale)

        #expect(session.state == .working(since: now.addingTimeInterval(-900)))
    }

    @Test func staleAgentsSnapshotPastRetentionDropsOut() {
        var stale = agents(.waiting(.permission, since: now.addingTimeInterval(-1)))
        stale.freshness = .stale(lastReceivedAt: now.addingTimeInterval(-AppConstants.deadSessionRetention))

        #expect(ClaudeSessionMerger.merge(hook: [], agents: [stale], now: now).isEmpty)
    }

    @Test func agentsUnknownWithoutHookStaysUnknown() {
        let merged = ClaudeSessionMerger.merge(hook: [], agents: [agents(.unknown(since: now))], now: now)

        #expect(merged.first?.state == .unknown(since: now))
        #expect(merged.first?.project == "cwd-name")
    }
}
