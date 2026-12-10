import Foundation
import Testing
@testable import DashboardCore

/// Claude's async `PreToolUse(X)` and `PermissionRequest(X)` may be stamped in either order: within
/// `claudePermissionPairTolerance` they are one pair and the permission wait wins.
@Suite struct ClaudePermissionPairingStateTests {
    private let t0 = Date(timeIntervalSince1970: 1_796_000_000)
    private let tolerance = AppConstants.claudePermissionPairTolerance

    private func start(_ tool: String, at offset: TimeInterval, provider: Provider = .claude) -> SessionEvent {
        SessionEvent(provider: provider, sessionId: "s1", project: "p", timestamp: t0.addingTimeInterval(offset),
                     kind: .toolStarted(tool))
    }

    private func permission(_ tool: String, at offset: TimeInterval, provider: Provider = .claude) -> SessionEvent {
        SessionEvent(provider: provider, sessionId: "s1", project: "p", timestamp: t0.addingTimeInterval(offset),
                     kind: .notification(.permission), action: tool)
    }

    private func state(_ events: SessionEvent..., at offset: TimeInterval = 10) -> SessionSnapshot? {
        var machine = SessionStateMachine()
        events.forEach { machine.apply($0) }
        return machine.snapshots(at: t0.addingTimeInterval(offset)).first
    }

    @Test func invertedPairWaitsWhicheverArrivesFirst() {
        let waiting = SessionState.waiting(.permission, since: t0.addingTimeInterval(-0.2))
        // Sorted by time: the permission first, then the tool start stamped 0.2 s later.
        #expect(state(permission("Bash", at: -0.2), start("Bash", at: 0))?.state == waiting)
        // In arrival order: the tool start first, then the older permission.
        #expect(state(start("Bash", at: 0), permission("Bash", at: -0.2))?.state == waiting)
        #expect(state(start("Bash", at: 0), permission("Bash", at: -0.2))?.lastAction == "Bash")
    }

    @Test func normalOrderStillWaits() {
        #expect(state(start("Bash", at: 0), permission("Bash", at: 0.2))?.state
            == .waiting(.permission, since: t0.addingTimeInterval(0.2)))
    }

    @Test func sameToolStartLaterResolves() {
        let working = SessionState.working(since: t0.addingTimeInterval(5))
        #expect(state(permission("Bash", at: -0.2), start("Bash", at: 0), start("Bash", at: 5))?.state == working)
        #expect(state(start("Bash", at: 0), permission("Bash", at: -0.2), start("Bash", at: 5))?.state == working)
        #expect(state(start("Bash", at: 0), permission("Bash", at: 0.2), start("Bash", at: 5))?.state == working)
    }

    /// A different tool cannot be the pair of this permission: it resolves the wait as it always did.
    @Test func differentToolWithinToleranceResolves() {
        #expect(state(permission("Bash", at: 0), start("Read", at: 0.5))?.state
            == .working(since: t0.addingTimeInterval(0.5)))
        #expect(state(start("Read", at: 0), permission("Bash", at: -0.2))?.state == .working(since: t0))
    }

    @Test func outsideTheToleranceNothingPairs() {
        #expect(state(start("Bash", at: 0), permission("Bash", at: -(tolerance + 0.5)))?.state == .working(since: t0))
        let late = tolerance + 0.5
        #expect(state(permission("Bash", at: 0), start("Bash", at: late))?.state == .working(since: t0.addingTimeInterval(late)))
    }

    /// The pair is the tool start that is still the session's last word: a later stop ends it.
    @Test func lateIsIgnoredOnceTheTurnMovedOn() {
        let stop = SessionEvent(provider: .claude, sessionId: "s1", project: "p", timestamp: t0.addingTimeInterval(0.5),
                                kind: .stopped)
        #expect(state(start("Bash", at: 0), stop, permission("Bash", at: -0.2))?.state
            == .ready(since: t0.addingTimeInterval(0.5)))
    }

    @Test func codexIsUnchanged() {
        #expect(state(start("Bash", at: 0, provider: .codex), permission("Bash", at: -0.2, provider: .codex))?.state
            == .working(since: t0))
        #expect(state(permission("Bash", at: 0, provider: .codex), start("Bash", at: 0.2, provider: .codex))?.state
            == .working(since: t0.addingTimeInterval(0.2)))
    }

    @Test func pairedStateSurvivesASaveAndRestore() throws {
        var machine = SessionStateMachine()
        machine.apply(permission("Bash", at: -0.2))
        let restored = try JSONDecoder().decode(SessionStateMachine.self, from: try JSONEncoder().encode(machine))
        var copy = restored
        copy.apply(start("Bash", at: 0))
        #expect(copy.snapshots(at: t0.addingTimeInterval(1)).first?.state == .waiting(.permission, since: t0.addingTimeInterval(-0.2)))
    }
}

@Suite struct ClaudePermissionPairingStoreTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let key = "claude:s1"

    private func text(_ tool: String, at offset: TimeInterval, provider: Provider = .claude) -> RequestText {
        RequestText(provider: provider, sessionId: "s1", observedAt: t0.addingTimeInterval(offset), kind: .permission,
                    toolName: tool, text: "swift build")
    }

    private func start(_ tool: String, at offset: TimeInterval, provider: Provider = .claude) -> SessionEvent {
        SessionEvent(provider: provider, sessionId: "s1", project: "p", timestamp: t0.addingTimeInterval(offset),
                     kind: .toolStarted(tool))
    }

    private var waiting: [SessionSnapshot] {
        [SessionSnapshot(provider: .claude, sessionId: "s1", project: "p", state: .waiting(.permission, since: t0),
                         lastAction: "Bash")]
    }

    @Test func invertedPairKeepsTheCommandWhicheverArrivesFirst() {
        var textFirst = PendingRequestStore()
        textFirst.insert(text("Bash", at: -0.2))
        textFirst.apply(start("Bash", at: 0))
        #expect(textFirst.shown(for: waiting)[key]?.text == "swift build")

        var eventFirst = PendingRequestStore()
        eventFirst.apply(start("Bash", at: 0))
        eventFirst.insert(text("Bash", at: -0.2))
        #expect(eventFirst.shown(for: waiting)[key]?.text == "swift build")
    }

    @Test func normalOrderKeepsTheCommand() {
        var store = PendingRequestStore()
        store.apply(start("Bash", at: 0))
        store.insert(text("Bash", at: 0.2))
        #expect(store.shown(for: waiting)[key]?.text == "swift build")
    }

    @Test func sameToolStartLaterResolves() {
        var store = PendingRequestStore()
        store.insert(text("Bash", at: -0.2))
        store.apply(start("Bash", at: 0))
        store.apply(start("Bash", at: 5))
        #expect(store.count == 0)
        store.insert(text("Bash", at: -0.2))
        #expect(store.count == 0)
    }

    @Test func differentToolWithinToleranceResolves() {
        var textFirst = PendingRequestStore()
        textFirst.insert(text("Bash", at: 0))
        textFirst.apply(start("Read", at: 0.5))
        #expect(textFirst.count == 0)

        var eventFirst = PendingRequestStore()
        eventFirst.apply(start("Read", at: 0))
        eventFirst.insert(text("Bash", at: -0.2))
        #expect(eventFirst.count == 0)
    }

    @Test func outsideTheToleranceNothingPairs() {
        var store = PendingRequestStore()
        store.apply(start("Bash", at: 0))
        store.insert(text("Bash", at: -(AppConstants.claudePermissionPairTolerance + 0.5)))
        #expect(store.count == 0)
    }

    @Test func codexIsUnchanged() {
        var store = PendingRequestStore()
        store.apply(start("Bash", at: 0, provider: .codex))
        store.insert(text("Bash", at: -0.2, provider: .codex))
        #expect(store.count == 0)
    }
}
