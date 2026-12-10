import Foundation
import Testing
@testable import DashboardCore

struct SessionStateMachineTests {
    private let t0 = Date(timeIntervalSince1970: 1_796_000_000)

    private func event(_ kind: SessionEvent.Kind, at offset: TimeInterval = 0, id: String = "s1",
                       provider: Provider = .claude) -> SessionEvent {
        SessionEvent(provider: provider, sessionId: id, project: "proj", timestamp: t0.addingTimeInterval(offset), kind: kind)
    }

    private func machine(_ events: SessionEvent...) -> SessionStateMachine {
        var machine = SessionStateMachine()
        events.forEach { machine.apply($0) }
        return machine
    }

    private func permission() -> SessionEvent.Kind {
        .notification(.permission)
    }

    private func subagent(_ kind: SessionEvent.Kind, at offset: TimeInterval) -> SessionEvent {
        SessionEvent(provider: .claude, sessionId: "s1", project: "proj", timestamp: t0.addingTimeInterval(offset),
                     kind: kind, isFromSubagent: true)
    }

    @Test func activityTracksTheLastEventAndTheEnd() {
        let working = machine(event(.toolStarted("Bash")), event(.toolStarted("Edit"), at: 40))
        #expect(working.snapshots(at: t0.addingTimeInterval(41)).first?.state == .working(since: t0))
        #expect(working.activity.lastEventAt == ["claude:s1": t0.addingTimeInterval(40)])
        #expect(working.activity.endedAt.isEmpty)

        let ended = machine(event(.toolStarted("Bash")), event(.ended, at: 50))
        #expect(ended.activity.lastEventAt.isEmpty)
        #expect(ended.activity.endedAt == ["claude:s1": t0.addingTimeInterval(50)])

        let resumed = machine(event(.toolStarted("Bash")), event(.ended, at: 50), event(.started, at: 60))
        #expect(resumed.activity.endedAt.isEmpty)
        #expect(resumed.activity.lastEventAt == ["claude:s1": t0.addingTimeInterval(60)])
    }

    @Test func permissionWaitLastsUntilTheBlockedWaitExpiry() {
        let machine = machine(event(.toolStarted("Bash")), event(permission(), at: 1))
        let before = machine.snapshots(at: t0.addingTimeInterval(1 + AppConstants.blockedWaitExpiry - 1)).first
        #expect(before?.state == .waiting(.permission, since: t0.addingTimeInterval(1)))
        #expect(before?.lastAction == "Bash")
    }

    @Test func permissionAndQuestionWaitsBecomeIdleAfterTwelveSilentHours() {
        let machine = machine(event(permission(), id: "p"), event(.notification(.question), id: "q"))
        let later = t0.addingTimeInterval(AppConstants.blockedWaitExpiry)
        let states = machine.snapshots(at: later).map(\.state)
        #expect(states == [.idle(since: later), .idle(since: later)])
        #expect(AppConstants.blockedWaitExpiry == 12 * 3600)
    }

    @Test func expiredBlockedWaitIsDroppedAfterTheRecentWindow() {
        let machine = machine(event(permission()))
        #expect(machine.snapshots(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1)).isEmpty)
    }

    @Test func permissionNotificationKeepsTheToolNameAsLastAction() {
        let machine = machine(event(.toolStarted("Bash")), event(permission(), at: 1))
        #expect(machine.snapshots(at: t0.addingTimeInterval(2)).first?.lastAction == "Bash")
    }

    @Test func questionDuringPermissionWaitKeepsPermissionAndSince() {
        let machine = machine(event(permission()), event(.notification(.question), at: 30))
        #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(.permission, since: t0))
    }

    @Test func questionWaitThenAnswered() {
        let waitingMachine = machine(
            event(.toolStarted("Read")), event(.notification(.question), at: 1), event(.notification(.question), at: 2))
        let waiting = waitingMachine.snapshots(at: t0.addingTimeInterval(3)).first
        #expect(waiting?.state == .waiting(.question, since: t0.addingTimeInterval(1)))
        let answeredMachine = machine(
            event(.toolStarted("Read")), event(.notification(.question), at: 1), event(.promptSubmitted, at: 5))
        let answered = answeredMachine.snapshots(at: t0.addingTimeInterval(6)).first
        #expect(answered?.state == .working(since: t0.addingTimeInterval(5)))
        #expect(answered?.lastAction == "Read")
    }

    @Test func planWaitIsApproval() {
        let waiting = machine(event(.toolStarted("Read")), event(.notification(.plan), at: 1))
        #expect(waiting.snapshots(at: t0.addingTimeInterval(2)).first?.state.statusKind == .awaitingApproval)
        #expect(WaitReason.plan.isApproval)
        let rejected = machine(event(.notification(.plan)), event(.promptSubmitted, at: 4))
        #expect(rejected.snapshots(at: t0.addingTimeInterval(5)).first?.state == .working(since: t0.addingTimeInterval(4)))
    }

    @Test func stopFailureFails() {
        let failed = machine(event(.toolStarted("Read")), event(.failed, at: 1))
        #expect(failed.snapshots(at: t0.addingTimeInterval(2)).first?.state == .failed(since: t0.addingTimeInterval(1)))
        let retried = machine(event(.failed), event(.promptSubmitted, at: 3))
        #expect(retried.snapshots(at: t0.addingTimeInterval(4)).first?.state == .working(since: t0.addingTimeInterval(3)))
    }

    @Test func subagentPermissionRequestDoesNotEndMainWait() {
        for reason in [WaitReason.question, .plan] {
            let machine = machine(
                event(.notification(reason)),
                subagent(.notification(.permission), at: 1), subagent(.promptSubmitted, at: 2), subagent(.failed, at: 3))
            #expect(machine.snapshots(at: t0.addingTimeInterval(4)).first?.state == .waiting(reason, since: t0))
        }
    }

    @Test func sessionStartIsIdleNotWorking() {
        let machine = machine(event(.started))
        #expect(machine.snapshots(at: t0.addingTimeInterval(1)).first?.state == .idle(since: t0))
    }

    @Test func sessionStartAfterFinishedWaitIsIdle() {
        let machine = machine(event(.stopped), event(.started, at: 5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(6)).first?.state == .idle(since: t0.addingTimeInterval(5)))
    }

    @Test func subagentEventsNeverEndAPermissionOrQuestionWait() {
        for reason in [WaitReason.permission, .question] {
            let machine = machine(
                event(.toolStarted("Bash")), event(.notification(reason), at: 1),
                subagent(.toolStarted("Read"), at: 2), subagent(.promptSubmitted, at: 3), subagent(.stopped, at: 4)
            )
            let snapshot = machine.snapshots(at: t0.addingTimeInterval(5)).first
            #expect(snapshot?.state == .waiting(reason, since: t0.addingTimeInterval(1)))
            #expect(snapshot?.lastAction == "Bash")
        }
    }

    @Test func mainSessionEventEndsTheWaitAfterSubagentEvents() {
        let machine = machine(event(permission()), subagent(.toolStarted("Read"), at: 2), event(.toolStarted("Bash"), at: 3))
        #expect(machine.snapshots(at: t0.addingTimeInterval(4)).first?.state == .working(since: t0.addingTimeInterval(3)))
    }

    @Test func subagentEventsStillUpdateAWorkingSession() {
        let machine = machine(event(.promptSubmitted), subagent(.toolStarted("Grep"), at: 2))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).first?.lastAction == "Grep")
    }

    @Test func heartbeatKeepsAWorkingSessionWorking() {
        let machine = machine(event(.promptSubmitted), event(.heartbeat, at: AppConstants.workingIdleExpiry - 1))
        let state = machine.snapshots(at: t0.addingTimeInterval(AppConstants.workingIdleExpiry + 60)).first?.state
        #expect(state == .working(since: t0))
    }

    @Test func interruptedGoesIdleNotReady() {
        let machine = machine(event(.promptSubmitted), event(.interrupted, at: 3))
        #expect(machine.snapshots(at: t0.addingTimeInterval(4)).first?.state == .idle(since: t0.addingTimeInterval(3)))
    }

    @Test func heartbeatAfterStopDoesNotResurrectWork() {
        let machine = machine(event(.promptSubmitted), event(.stopped, at: 1), event(.heartbeat, at: 2))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).first?.state == .ready(since: t0.addingTimeInterval(1)))
    }

    @Test func pruneDropsSessionsThatNoLongerShowAndKeepsUnexpiredWaits() {
        var machine = machine(
            event(.stopped, id: "old"),
            event(permission(), at: AppConstants.recentSessionWindow - 3600, id: "blocked"),
            event(.promptSubmitted, at: AppConstants.recentSessionWindow, id: "new")
        )
        let before = machine
        machine.prune(at: t0.addingTimeInterval(AppConstants.recentSessionWindow))
        #expect(machine == before)

        machine.prune(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1))
        #expect(Set(machine.snapshots(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1)).map(\.sessionId)) == ["blocked", "new"])
        #expect(machine != before)
    }

    @Test func pruneForgetsOldTombstones() {
        var machine = machine(event(.started), event(.ended, at: 1))
        machine.prune(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 2))
        machine.apply(event(.toolStarted("X"), at: 0.5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).map(\.sessionId) == ["s1"])
    }

    @Test func finishedWaitBecomesIdleAfterTwoHours() {
        let machine = machine(event(.stopped))
        #expect(machine.snapshots(at: t0.addingTimeInterval(119 * 60)).first?.state == .ready(since: t0))
        let later = machine.snapshots(at: t0.addingTimeInterval(121 * 60)).first?.state
        #expect(later == .idle(since: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    @Test func silentWorkingBecomesIdleAfterTenMinutes() {
        let machine = machine(event(.promptSubmitted))
        #expect(machine.snapshots(at: t0.addingTimeInterval(9 * 60)).first?.state == .working(since: t0))
        let later = machine.snapshots(at: t0.addingTimeInterval(11 * 60)).first?.state
        #expect(later == .idle(since: t0.addingTimeInterval(AppConstants.workingIdleExpiry)))
    }

    @Test func sessionEndRemovesSession() {
        let machine = machine(event(.started), event(.ended, at: 5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(6)).isEmpty)
    }

    @Test func orderingWaitingThenWorkingThenIdle() {
        let machine = machine(
            event(.stopped, at: -3 * 3600, id: "idle-old"),
            event(.stopped, at: -2.5 * 3600, id: "idle-new"),
            event(.toolStarted("Read"), at: -100, id: "work-old"),
            event(.toolStarted("Edit"), at: -50, id: "work-new"),
            event(permission(), at: -40, id: "wait-new"),
            event(.notification(.question), at: -60, id: "wait-old")
        )
        let ids = machine.snapshots(at: t0).map(\.sessionId)
        #expect(ids == ["wait-old", "wait-new", "work-new", "work-old", "idle-new", "idle-old"])
    }

    @Test func outOfOrderEventIsIgnored() {
        let machine = machine(event(.toolStarted("Edit"), at: 10), event(.stopped, at: 5))
        let snapshot = machine.snapshots(at: t0.addingTimeInterval(11)).first
        #expect(snapshot?.state == .working(since: t0.addingTimeInterval(10)))
        #expect(snapshot?.lastAction == "Edit")
    }

    @Test func equalTimestampsAreApplied() {
        let machine = machine(event(.toolStarted("Edit"), at: 10), event(.stopped, at: 10))
        #expect(machine.snapshots(at: t0.addingTimeInterval(11)).first?.state == .ready(since: t0.addingTimeInterval(10)))
    }

    @Test func lastActionFollowsToolsAndIsKeptWhenEventHasNone() {
        let machine = machine(event(.toolStarted("Bash")), event(.promptSubmitted, at: 1), event(.stopped, at: 2))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).first?.lastAction == "Bash")
    }

    /// An empty tool name (any provider) carries no action: the one already shown stays.
    @Test func emptyToolNameKeepsThePreviousAction() {
        for provider in Provider.allCases {
            let machine = machine(event(.toolStarted("Bash"), provider: provider), event(.toolStarted(""), at: 1, provider: provider))
            let snapshot = machine.snapshots(at: t0.addingTimeInterval(2)).first
            #expect(snapshot?.lastAction == "Bash", "\(provider)")
            #expect(snapshot?.state == .working(since: t0), "\(provider)")
        }
        let first = machine(event(.toolStarted("")))
        #expect(first.snapshots(at: t0.addingTimeInterval(1)).first?.lastAction == nil)
    }

    @Test func toolAfterPermissionWaitReturnsToWorking() {
        let machine = machine(event(permission()), event(.toolStarted("Bash"), at: 5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(6)).first?.state == .working(since: t0.addingTimeInterval(5)))
    }

    @Test func sameReasonNotificationKeepsOriginalSince() {
        let machine = machine(event(permission()), event(permission(), at: 30))
        #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(.permission, since: t0))
    }

    /// Claude Code 2.1.339: `PreToolUse` + `PermissionRequest` for AskUserQuestion, then ~6 s later the generic
    /// `permission_prompt` ("Claude needs your permission"). It is a reminder, not a new wait.
    @Test func genericPermissionPromptKeepsAQuestionWait() throws {
        let machine = try liveMachine(.notification(.question), prompt: #"Claude needs your permission"#)
        #expect(machine.snapshots(at: t0.addingTimeInterval(7)).first?.state == .waiting(.question, since: t0))
    }

    @Test func planApprovalPromptKeepsAPlanWait() throws {
        let machine = try liveMachine(.notification(.plan), prompt: #"Claude Code needs your approval for the plan"#)
        #expect(machine.snapshots(at: t0.addingTimeInterval(7)).first?.state == .waiting(.plan, since: t0))
    }

    @Test func genericPermissionPromptKeepsABashPermissionWaitAndItsSince() {
        var machine = SessionStateMachine()
        machine.apply(event(.toolStarted("Bash")))
        machine.apply(SessionEvent(provider: .claude, sessionId: "s1", project: "proj", timestamp: t0.addingTimeInterval(0.2),
                                   kind: .notification(.permission), action: "Bash"))
        machine.apply(event(permission(), at: 6))
        #expect(machine.snapshots(at: t0.addingTimeInterval(7)).first?.state
            == .waiting(.permission, since: t0.addingTimeInterval(0.2)))
    }

    @Test func genericPermissionPromptFromWorkingStillWaitsForPermission() throws {
        let line = #"{"ts":1796000001,"event":"Notification","payload":{"session_id":"s1","notification_type":"permission_prompt","message":"Claude needs your permission"}}"#
        let prompt = try #require(HookEventParser.parse(line: line))
        let machine = machine(event(.toolStarted("Read")), prompt)
        #expect(machine.snapshots(at: t0.addingTimeInterval(2)).first?.state == .waiting(.permission, since: t0.addingTimeInterval(1)))
    }

    @Test func permissionKeepsAnyWaitReasonAndItsSince() {
        for reason in [WaitReason.question, .plan, .dialog] {
            let machine = machine(event(.notification(reason)), event(permission(), at: 30))
            #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(reason, since: t0))
        }
    }

    /// A real `PermissionRequest(Bash)` names its tool: it is a new permission wait, unlike the tool-less reminder.
    @Test func toolPermissionRequestReplacesAQuestionPlanOrDialogWait() {
        for reason in [WaitReason.question, .plan, .dialog] {
            var machine = machine(event(.notification(reason)))
            machine.apply(SessionEvent(provider: .claude, sessionId: "s1", project: "proj", timestamp: t0.addingTimeInterval(30),
                                       kind: .notification(.permission), action: "Bash"))
            #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state
                == .waiting(.permission, since: t0.addingTimeInterval(30)))
        }
    }

    @Test func samePermissionRequestDuringAPermissionWaitKeepsSince() {
        var machine = machine()
        for offset in [0.0, 30] {
            machine.apply(SessionEvent(provider: .claude, sessionId: "s1", project: "proj", timestamp: t0.addingTimeInterval(offset),
                                       kind: .notification(.permission), action: "Bash"))
        }
        #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(.permission, since: t0))
    }

    @Test func permissionFromIdleOrReadyStartsAPermissionWait() {
        for first in [SessionEvent.Kind.started, .stopped] {
            let machine = machine(event(first), event(permission(), at: 30))
            #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(.permission, since: t0.addingTimeInterval(30)))
        }
    }

    /// The live pair (`PreToolUse` and `PermissionRequest` 0.2 ms apart), then the parsed generic prompt 6 s later.
    private func liveMachine(_ wait: SessionEvent.Kind, prompt message: String) throws -> SessionStateMachine {
        let line = #"{"ts":1796000006,"event":"Notification","payload":{"session_id":"s1","notification_type":"permission_prompt","message":"\#(message)"}}"#
        let prompt = try #require(HookEventParser.parse(line: line))
        return machine(event(wait), event(wait, at: 0.0002), prompt)
    }

    @Test func repeatedWorkingEventsKeepOriginalSince() {
        let machine = machine(event(.promptSubmitted), event(.toolStarted("Read"), at: 20), event(.toolStarted("Read"), at: 40))
        #expect(machine.snapshots(at: t0.addingTimeInterval(41)).first?.state == .working(since: t0))
    }

    @Test func workingAfterWaitStartsNewSince() {
        let machine = machine(event(.toolStarted("A")), event(.stopped, at: 10), event(.promptSubmitted, at: 20))
        #expect(machine.snapshots(at: t0.addingTimeInterval(21)).first?.state == .working(since: t0.addingTimeInterval(20)))
    }

    @Test func staleSessionsAreExcludedAfterTheRecentWindow() {
        let machine = machine(
            event(.stopped, id: "finished"),
            event(.toolStarted("X"), id: "working"),
            event(permission(), id: "blocked"),
            event(.notification(.question), id: "asking")
        )
        #expect(machine.snapshots(at: t0.addingTimeInterval(AppConstants.recentSessionWindow)).count == 4)
        #expect(machine.snapshots(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1)).isEmpty)
    }

    @Test func eventAfterEndRecreatesSession() {
        let machine = machine(event(.started), event(.ended, at: 1), event(.promptSubmitted, at: 2))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).first?.state == .working(since: t0.addingTimeInterval(2)))
    }

    @Test func sameSessionIdOnDifferentProvidersStaysSeparate() {
        let machine = machine(event(.started, provider: .claude), event(.stopped, provider: .codex))
        #expect(machine.snapshots(at: t0.addingTimeInterval(1)).count == 2)
    }

    @Test func olderEventAfterEndDoesNotResurrectSession() {
        let machine = machine(event(.started), event(.ended, at: 10), event(.toolStarted("Read"), at: 5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(11)).isEmpty)
    }

    @Test func equalTimestampEventAfterEndRecreatesSession() {
        let machine = machine(event(.started), event(.ended, at: 10), event(.promptSubmitted, at: 10))
        #expect(machine.snapshots(at: t0.addingTimeInterval(11)).count == 1)
    }

    @Test func tombstonesArePrunedAfterRecentWindow() {
        var machine = machine(event(.started, id: "a"), event(.ended, at: 1, id: "a"))
        machine.apply(event(.started, at: AppConstants.recentSessionWindow + 10, id: "b"))
        machine.apply(event(.toolStarted("X"), at: 0.5, id: "a"))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).map(\.sessionId).contains("a"))
    }

    @Test func finishedThenIdleNotificationStaysFinishedAndExpires() {
        let machine = machine(event(.toolStarted("Edit")), event(.stopped), event(.notification(.question), at: 60))
        let early = machine.snapshots(at: t0.addingTimeInterval(61)).first
        #expect(early?.state == .ready(since: t0))
        #expect(early?.lastAction == "Edit")
        #expect(machine.snapshots(at: t0.addingTimeInterval(2 * 3600 + 60)).first?.state
            == .idle(since: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    @Test func finishedThenPermissionNotificationWaitsForPermission() {
        let machine = machine(event(.stopped), event(permission(), at: 60))
        #expect(machine.snapshots(at: t0.addingTimeInterval(61)).first?.state == .waiting(.permission, since: t0.addingTimeInterval(60)))
    }

    @Test func finishedWaitExpiresExactlyAtTwoHours() {
        let machine = machine(event(.stopped))
        let state = machine.snapshots(at: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)).first?.state
        #expect(state == .idle(since: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    @Test func workingExpiresExactlyAtTenMinutes() {
        let machine = machine(event(.promptSubmitted))
        let state = machine.snapshots(at: t0.addingTimeInterval(AppConstants.workingIdleExpiry)).first?.state
        #expect(state == .idle(since: t0.addingTimeInterval(AppConstants.workingIdleExpiry)))
    }

    @Test func stopMakesSessionReadyNotWaiting() {
        let machine = machine(event(.promptSubmitted), event(.stopped, at: 5))
        let snapshots = machine.snapshots(at: t0.addingTimeInterval(6))
        #expect(snapshots.first?.state == .ready(since: t0.addingTimeInterval(5)))
        let state = DashboardStateBuilder.build(
            sessions: snapshots, figures: ArchiveFigures(daily: [], topProjectsToday: [], limits: [:], recentTokens: [:]),
            now: t0.addingTimeInterval(6)
        )
        #expect(state.waitingCount == 0)
        #expect(state.readyCount == 1)
    }

    @Test func readyExpiresToIdleAfterTwoHours() {
        let machine = machine(event(.stopped))
        #expect(machine.snapshots(at: t0.addingTimeInterval(AppConstants.finishedWaitExpiry - 1)).first?.state == .ready(since: t0))
        #expect(machine.snapshots(at: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)).first?.state
            == .idle(since: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    /// A failed run is shown like a ready answer: it becomes idle `finishedWaitExpiry` after it failed.
    @Test func failedExpiresToIdleAfterTwoHours() {
        let machine = machine(event(.promptSubmitted, provider: .antigravity), event(.failed, at: 5, provider: .antigravity))
        let failedAt = t0.addingTimeInterval(5)
        #expect(machine.snapshots(at: failedAt.addingTimeInterval(AppConstants.finishedWaitExpiry - 1)).first?.state
            == .failed(since: failedAt))
        #expect(machine.snapshots(at: failedAt.addingTimeInterval(AppConstants.finishedWaitExpiry)).first?.state
            == .idle(since: failedAt.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    @Test func sandboxAndDialogNotificationsWait() {
        for reason in [WaitReason.sandbox, .dialog] {
            let snapshot = machine(event(.notification(reason))).snapshots(at: t0.addingTimeInterval(1)).first
            #expect(snapshot?.state == .waiting(reason, since: t0))
        }
    }
}
