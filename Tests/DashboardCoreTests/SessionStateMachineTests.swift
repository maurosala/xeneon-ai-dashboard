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

    private func permission(_ message: String? = nil) -> SessionEvent.Kind {
        .notification(.permission, message: message)
    }

    @Test func permissionWaitNeverExpires() {
        let machine = machine(event(permission("Allow Bash?")))
        let snapshot = machine.snapshots(at: t0.addingTimeInterval(3 * 86_400)).first
        #expect(snapshot?.state == .waiting(.permission, since: t0))
        #expect(snapshot?.lastAction == "Allow Bash?")
    }

    @Test func finishedWaitBecomesIdleAfterTwoHours() {
        let machine = machine(event(.stopped))
        #expect(machine.snapshots(at: t0.addingTimeInterval(119 * 60)).first?.state == .waiting(.finished, since: t0))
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
            event(.notification(.question, message: nil), at: -60, id: "wait-old")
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
        #expect(machine.snapshots(at: t0.addingTimeInterval(11)).first?.state == .waiting(.finished, since: t0.addingTimeInterval(10)))
    }

    @Test func lastActionFollowsToolsAndIsKeptWhenEventHasNone() {
        let machine = machine(event(.toolStarted("Bash")), event(.promptSubmitted, at: 1), event(.stopped, at: 2))
        #expect(machine.snapshots(at: t0.addingTimeInterval(3)).first?.lastAction == "Bash")
    }

    @Test func toolAfterPermissionWaitReturnsToWorking() {
        let machine = machine(event(permission()), event(.toolStarted("Bash"), at: 5))
        #expect(machine.snapshots(at: t0.addingTimeInterval(6)).first?.state == .working(since: t0.addingTimeInterval(5)))
    }

    @Test func sameReasonNotificationKeepsOriginalSince() {
        let machine = machine(event(permission("a")), event(permission("b"), at: 30))
        let snapshot = machine.snapshots(at: t0.addingTimeInterval(31)).first
        #expect(snapshot?.state == .waiting(.permission, since: t0))
        #expect(snapshot?.lastAction == "b")
    }

    @Test func differentReasonNotificationResetsSince() {
        let machine = machine(event(permission()), event(.notification(.question, message: nil), at: 30))
        #expect(machine.snapshots(at: t0.addingTimeInterval(31)).first?.state == .waiting(.question, since: t0.addingTimeInterval(30)))
    }

    @Test func repeatedWorkingEventsKeepOriginalSince() {
        let machine = machine(event(.promptSubmitted), event(.toolStarted("Read"), at: 20), event(.toolStarted("Read"), at: 40))
        #expect(machine.snapshots(at: t0.addingTimeInterval(41)).first?.state == .working(since: t0))
    }

    @Test func workingAfterWaitStartsNewSince() {
        let machine = machine(event(.toolStarted("A")), event(.stopped, at: 10), event(.promptSubmitted, at: 20))
        #expect(machine.snapshots(at: t0.addingTimeInterval(21)).first?.state == .working(since: t0.addingTimeInterval(20)))
    }

    @Test func staleSessionsAreExcludedExceptBlockedOnes() {
        let machine = machine(
            event(.stopped, id: "finished"),
            event(.toolStarted("X"), id: "working"),
            event(permission(), id: "blocked"),
            event(.notification(.question, message: nil), id: "asking")
        )
        let ids = machine.snapshots(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1)).map(\.sessionId)
        #expect(Set(ids) == ["blocked", "asking"])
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
        let machine = machine(event(.toolStarted("Edit")), event(.stopped), event(.notification(.question, message: "Claude is waiting for your input"), at: 60))
        let early = machine.snapshots(at: t0.addingTimeInterval(61)).first
        #expect(early?.state == .waiting(.finished, since: t0))
        #expect(early?.lastAction == "Edit")
        #expect(machine.snapshots(at: t0.addingTimeInterval(2 * 3600 + 60)).first?.state
            == .idle(since: t0.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }

    @Test func finishedThenPermissionNotificationWaitsForPermission() {
        let machine = machine(event(.stopped), event(permission("Allow?"), at: 60))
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
}
