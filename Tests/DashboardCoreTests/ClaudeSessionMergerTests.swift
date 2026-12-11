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

    /// The hook's ready answer wins the state and the agents' background command flag stays: the row shows both.
    @Test func hookReadyKeepsTheAgentsBackgroundCommand() throws {
        var idle = agents(.idle(since: now))
        idle.runsBackgroundCommand = true
        let session = try merge(hook: hook(.ready(since: now.addingTimeInterval(-60))), agents: idle)
        #expect(session.state == .ready(since: now.addingTimeInterval(-60)))
        #expect(session.showsBackgroundCommand)
    }

    @Test func hookReadyRefinesAgentsIdle() throws {
        let readySince = now.addingTimeInterval(-300)
        let session = try merge(hook: hook(.ready(since: readySince)), agents: agents(.idle(since: now)))

        #expect(session.state == .ready(since: readySince))
        expectAgentsIdentity(session)
    }

    @Test func hookQuestionBeatsAgentsPermission() throws {
        let since = now.addingTimeInterval(-60)
        for reason in [WaitReason.question, .plan] {
            let session = try merge(hook: hook(.waiting(reason, since: since)), agents: agents(.waiting(.permission, since: now)))
            #expect(session.state == .waiting(reason, since: since))
            #expect(!session.waitObservedOnly)
        }
        let permission = try merge(hook: hook(.waiting(.permission, since: since)), agents: agents(.waiting(.question, since: now)))
        #expect(permission.state == .waiting(.question, since: now))
    }

    @Test func hookFailedBeatsAgentsIdleWhileAlive() throws {
        let failedSince = now.addingTimeInterval(-300)
        let session = try merge(hook: hook(.failed(since: failedSince)), agents: agents(.idle(since: now)))
        #expect(session.state == .failed(since: failedSince))
        expectAgentsIdentity(session)
    }

    @Test func agentsIdleWinsOverFailedOnceProcessEnded() throws {
        var dead = agents(.idle(since: now))
        dead.liveness = .noProcess(since: now)
        let session = try merge(hook: hook(.failed(since: now.addingTimeInterval(-300))), agents: dead)
        #expect(session.state == .idle(since: now))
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

    private func staleWait(lastRead: Date) -> SessionSnapshot {
        var stale = agents(.waiting(.permission, since: lastRead.addingTimeInterval(-300)))
        stale.freshness = .stale(lastReceivedAt: lastRead)
        stale.waitObservedOnly = true
        return stale
    }

    private func merge(hook: SessionSnapshot?, activity: HookActivity, agents: SessionSnapshot) throws -> SessionSnapshot {
        let merged = ClaudeSessionMerger.merge(hook: hook.map { [$0] } ?? [], activity: activity, agents: [agents], now: now)
        #expect(merged.count == 1)
        return try #require(merged.first)
    }

    /// The hook `working` started before the last read (its `since` never moves across tool events), but a tool event
    /// came after it: the hooks know better than the stale wait.
    @Test func staleAgentsWaitYieldsToALaterHookEvent() throws {
        let lastRead = now.addingTimeInterval(-600)
        let workingSince = lastRead.addingTimeInterval(-1200)
        let activity = HookActivity(lastEventAt: ["claude:s": lastRead.addingTimeInterval(30)])

        let session = try merge(hook: hook(.working(since: workingSince)), activity: activity, agents: staleWait(lastRead: lastRead))

        #expect(session.state == .working(since: workingSince))
        #expect(!session.waitObservedOnly)
        #expect(session.freshness == .fresh)
        expectAgentsIdentity(session)
    }

    @Test func staleAgentsStateStandsWhenTheHooksWereSilentSinceTheLastRead() throws {
        let lastRead = now.addingTimeInterval(-600)
        let activity = HookActivity(lastEventAt: ["claude:s": lastRead.addingTimeInterval(-1)])

        let session = try merge(
            hook: hook(.working(since: lastRead.addingTimeInterval(-60))), activity: activity, agents: staleWait(lastRead: lastRead)
        )

        #expect(session.state == .waiting(.permission, since: lastRead.addingTimeInterval(-300)))
        #expect(session.freshness == .stale(lastReceivedAt: lastRead))
    }

    @Test func staleAgentsWaitShowsAsEndedAfterALaterSessionEnd() throws {
        let lastRead = now.addingTimeInterval(-600)
        let endedAt = lastRead.addingTimeInterval(45)
        let activity = HookActivity(endedAt: ["claude:s": endedAt])

        let session = try merge(hook: nil, activity: activity, agents: staleWait(lastRead: lastRead))

        #expect(session.state == .idle(since: endedAt))
        #expect(session.liveness == .noProcess(since: endedAt))
        #expect(session.hasEndedProcess)
        #expect(!session.waitObservedOnly)
        #expect(session.freshness == .fresh)
        #expect(SessionGroups.make([session], now: now).requests.isEmpty)
    }

    @Test func sessionEndBeforeTheLastReadLeavesTheStaleViewAlone() throws {
        let lastRead = now.addingTimeInterval(-600)
        let activity = HookActivity(endedAt: ["claude:s": lastRead.addingTimeInterval(-5)])

        let session = try merge(hook: nil, activity: activity, agents: staleWait(lastRead: lastRead))

        #expect(session.state.isWaiting)
        #expect(!session.hasEndedProcess)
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
