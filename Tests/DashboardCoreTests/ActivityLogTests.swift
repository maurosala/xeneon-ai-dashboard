import Foundation
import Testing
@testable import DashboardCore

private let t0 = Date(timeIntervalSince1970: 1_796_715_700)

private func session(_ state: SessionState, tool: String? = nil, id: String = "s1", provider: Provider = .claude) -> SessionSnapshot {
    SessionSnapshot(provider: provider, sessionId: id, project: "xeneon", state: state, lastAction: tool)
}

/// Every `String` reachable from `value` (stored properties, enum payloads, collections), via `Mirror`.
func reflectedStrings(in value: Any) -> [String] {
    if let string = value as? String { return [string] }
    return Mirror(reflecting: value).children.flatMap { reflectedStrings(in: $0.value) }
}

@Suite struct ActivityLogTests {
    @Test func waitingProducesNeedsApproval() throws {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0)), after: session(.waiting(.permission, since: t0 + 5)),
                   at: t0 + 5, source: .hooks)
        let event = try #require(log.events.first)
        #expect(log.events.count == 1)
        #expect(event.kind == .needsApproval(.permission, tool: nil))
        #expect(event.attention == .high)
        #expect(event.isPrimary)
        #expect(event.at == t0 + 5)
        #expect(event.sessionKey == "claude:s1")
        #expect(event.project == "xeneon")
        #expect(event.provider == .claude)
        #expect(event.source == .hooks)
    }

    /// The tool of a permission wait comes from the snapshot's last action; none known leaves it nil.
    @Test func needsApprovalCarriesTheWaitingTool() {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0)), after: session(.waiting(.permission, since: t0 + 5), tool: "Bash"),
                   at: t0 + 5, source: .hooks)
        #expect(log.events.map(\.kind) == [.needsApproval(.permission, tool: "Bash")])
    }

    /// The tool is not part of an event's identity, like a failure's category.
    @Test func approvalIdentityDropsTheTool() {
        #expect(ActivityKind.needsApproval(.permission, tool: "Bash").identity == .needsApproval(.permission, tool: nil))
        #expect(ActivityKind.needsApproval(.plan, tool: nil).identity == .needsApproval(.plan, tool: nil))
    }

    @Test func approvalWithToolReplacesHeldOneWithout() {
        var log = ActivityLog()
        let before = session(.working(since: t0))
        log.record(before: before, after: session(.waiting(.permission, since: t0 + 5)), at: t0 + 5, source: .hooks)
        log.record(before: before, after: session(.waiting(.permission, since: t0 + 5), tool: "Bash"), at: t0 + 5,
                   source: .claudeAgents)
        #expect(log.events.map(\.kind) == [.needsApproval(.permission, tool: "Bash")])

        // The other way round: a held tool is kept, nothing is logged twice.
        var other = ActivityLog()
        other.record(before: before, after: session(.waiting(.permission, since: t0 + 5), tool: "Bash"), at: t0 + 5, source: .hooks)
        other.record(before: before, after: session(.waiting(.permission, since: t0 + 5)), at: t0 + 5, source: .claudeAgents)
        #expect(other.events.map(\.kind) == [.needsApproval(.permission, tool: "Bash")])
    }

    @Test func questionProducesNeedsAnswer() {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0)), after: session(.waiting(.question, since: t0 + 5)),
                   at: t0 + 5, source: .hooks)
        #expect(log.events.map(\.kind) == [.needsAnswer(.question)])
        #expect(log.events.first?.attention == .high)
    }

    /// Test D: a ready answer is logged as such, and it does not ask for the user like a request does.
    @Test func stopProducesAnswerReady() {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0)), after: session(.ready(since: t0 + 5)), at: t0 + 5, source: .hooks)
        #expect(log.events.map(\.kind) == [.answerReady])
        #expect(log.events.first?.attention != .high)
        #expect(log.events.first?.attention == .medium)
    }

    @Test func promptProducesStartedWorking() {
        var log = ActivityLog()
        log.record(before: session(.idle(since: t0)), after: session(.working(since: t0 + 5)), at: t0 + 5, source: .hooks)
        #expect(log.events.map(\.kind) == [.startedWorking])
        #expect(log.events.first?.attention == .medium)
    }

    /// Review Focus 1: a working session repeating its tool every second logs it once.
    @Test func sameToolRepeatedLogsOnce() {
        var log = ActivityLog()
        let working = session(.working(since: t0), tool: "Bash")
        log.record(before: session(.idle(since: t0 - 60)), after: working, at: t0, source: .hooks)
        for second in 1...10 {
            log.record(before: working, after: working, at: t0 + TimeInterval(second), source: .hooks)
        }
        #expect(log.events.map(\.kind) == [.toolChanged("Bash"), .startedWorking])
    }

    @Test func toolChangeWhileWorkingIsSecondary() {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0), tool: "Bash"), after: session(.working(since: t0), tool: "Edit"),
                   at: t0 + 3, source: .hooks)
        #expect(log.events.map(\.kind) == [.toolChanged("Edit")])
        #expect(log.events.first?.isPrimary == false)
        #expect(log.events.first?.attention == .low)
        // A wait naming a tool is a state change, never a tool line.
        log.record(before: session(.working(since: t0), tool: "Edit"),
                   after: session(.waiting(.permission, since: t0 + 4), tool: "Write"), at: t0 + 4, source: .hooks)
        #expect(log.events.map(\.kind) == [.needsApproval(.permission, tool: "Write"), .toolChanged("Edit")])
    }

    @Test func sessionGoneProducesEndedAndFailureKeepsItsKind() {
        var log = ActivityLog()
        log.record(before: session(.working(since: t0)), after: session(.failed(since: t0 + 1)), at: t0 + 1, source: .hooks,
                   failure: .rateLimit)
        log.record(before: session(.failed(since: t0 + 1)), after: nil, at: t0 + 2, source: .hooks)
        #expect(log.events.map(\.kind) == [.ended, .failed(.rateLimit)])
        #expect(log.events.map(\.attention) == [.low, .high])
    }

    @Test func capacityDropsOldest() {
        var log = ActivityLog()
        for index in 0...AppConstants.activityLogCapacity {
            log.record(before: nil, after: session(.idle(since: t0), id: "s\(index)"), at: t0 + TimeInterval(index),
                       source: .hooks)
        }
        #expect(log.events.count == AppConstants.activityLogCapacity)
        #expect(log.events.first?.sessionKey == "claude:s\(AppConstants.activityLogCapacity)")
        #expect(!log.events.contains { $0.sessionKey == "claude:s0" })
        #expect(log.events.map(\.at) == log.events.map(\.at).sorted(by: >))
    }

    /// Over capacity the oldest tool change goes first: a busy session's tools never push state changes out. A
    /// primary line goes only when no secondary one is left.
    @Test func capacityDropsOldestSecondaryFirst() {
        var log = ActivityLog()
        let start = session(.idle(since: t0), id: "first")
        log.record(before: nil, after: start, at: t0, source: .hooks)
        let busy = session(.working(since: t0 + 1), id: "busy")
        log.record(before: nil, after: busy, at: t0 + 1, source: .hooks)
        for index in 0..<AppConstants.activityLogCapacity {
            log.record(before: busy, after: session(.working(since: t0 + 1), tool: "Tool\(index)", id: "busy"),
                       at: t0 + 2 + TimeInterval(index), source: .hooks)
        }
        #expect(log.events.count == AppConstants.activityLogCapacity)
        #expect(log.events.filter(\.isPrimary).map(\.kind) == [.startedWorking, .idle], "both state changes kept")
        #expect(log.events.first?.kind == .toolChanged("Tool\(AppConstants.activityLogCapacity - 1)"))
        #expect(!log.events.contains { $0.kind == .toolChanged("Tool0") }, "the oldest tool change went")
        #expect(!log.events.contains { $0.kind == .toolChanged("Tool1") })
        #expect(log.events.map(\.at) == log.events.map(\.at).sorted(by: >))
    }

    @Test func duplicateAcrossSourcesSkipped() {
        var log = ActivityLog()
        let before = session(.working(since: t0))
        let after = session(.waiting(.permission, since: t0 + 5))
        log.record(before: before, after: after, at: t0 + 5, source: .hooks)
        log.record(before: before, after: after, at: t0 + 5, source: .claudeAgents)
        #expect(log.events.count == 1)
        #expect(log.events.first?.source == .hooks)
        // Same kind at another time is another event.
        log.record(before: before, after: session(.waiting(.permission, since: t0 + 9)), at: t0 + 9, source: .claudeAgents)
        #expect(log.events.count == 2)
    }

    /// The replay cannot know a failure's category (texts are never written); the live event can. Whichever comes
    /// first, one event stays, with the category.
    @Test func failureKindReplacesBareFailure() {
        let before = session(.working(since: t0))
        let after = session(.failed(since: t0 + 1))
        var liveFirst = ActivityLog()
        liveFirst.record(before: before, after: after, at: t0 + 1, source: .hooks, failure: .serverError)
        liveFirst.record(before: before, after: after, at: t0 + 1, source: .hooks)
        var bareFirst = ActivityLog()
        bareFirst.record(before: before, after: after, at: t0 + 1, source: .hooks)
        bareFirst.record(before: before, after: after, at: t0 + 1, source: .hooks, failure: .serverError)
        #expect(liveFirst.events.map(\.kind) == [.failed(.serverError)])
        #expect(bareFirst.events.map(\.kind) == [.failed(.serverError)])
        // Another category never replaces a known one.
        bareFirst.record(before: before, after: after, at: t0 + 1, source: .hooks, failure: .rateLimit)
        #expect(bareFirst.events.map(\.kind) == [.failed(.serverError)])
    }

    @Test func hasEndedLooksAtTheNewestEvent() {
        var log = ActivityLog()
        #expect(!log.hasEnded("claude:s1"))
        log.record(before: session(.idle(since: t0)), after: nil, at: t0 + 1, source: .hooks)
        #expect(log.hasEnded("claude:s1"))
        log.record(before: nil, after: session(.working(since: t0 + 2)), at: t0 + 2, source: .hooks)
        #expect(!log.hasEnded("claude:s1"))   // resumed
    }

    @Test func seedSkipsDuplicatesAndKeepsOrder() {
        var live = ActivityLog()
        live.record(before: session(.idle(since: t0)), after: session(.working(since: t0 + 5)), at: t0 + 5, source: .hooks)
        var replayed = ActivityLog()
        replayed.record(before: nil, after: session(.idle(since: t0)), at: t0, source: .hooks)
        replayed.record(before: session(.idle(since: t0)), after: session(.working(since: t0 + 5)), at: t0 + 5, source: .hooks)
        live.seed(with: replayed.events)
        #expect(live.events.map(\.kind) == [.startedWorking, .idle])
    }

    /// Privacy: with request texts holding a marker pending (a question and a failure), no event holds any text but
    /// the project, tool names and enum values.
    @Test func eventsCarryNoRequestText() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let marker = "SECRET-MARKER-\(UUID().uuidString)"
        try box.appendHookEvents([
            activityHookLine("UserPromptSubmit", session: "s1", at: t0),
            activityHookLine("PreToolUse", session: "s1", at: t0 + 1, extra: #","tool_name":"AskUserQuestion""#),
            activityHookLine("UserPromptSubmit", session: "s2", at: t0),
            activityHookLine("StopFailure", session: "s2", at: t0 + 2),
        ])
        let engine = try box.makeEngine()
        let loud = [RequestQuestion(header: marker, question: marker, options: [marker], multiSelect: false)]
        _ = try await engine.applyRequestText(
            RequestText(provider: .claude, sessionId: "s1", observedAt: t0 + 1, kind: .question, questions: loud, text: marker),
            now: t0 + 3)
        _ = try await engine.applyRequestText(
            RequestText(provider: .claude, sessionId: "s2", observedAt: t0 + 2, kind: .failure, text: marker,
                        failure: .serverError),
            now: t0 + 3)
        let state = try await engine.refresh(now: t0 + 3)
        #expect(state.requests.count == 2)
        // s1 started and asks; s2 started and failed. The launch replay adds no duplicate.
        #expect(state.activity.count == 4)
        #expect(state.activity.contains { $0.kind == .needsAnswer(.question) })
        #expect(state.activity.contains { $0.kind == .failed(.serverError) })
        let strings = state.activity.flatMap { reflectedStrings(in: $0) }
        #expect(!strings.isEmpty)
        #expect(strings.allSatisfy { !$0.contains(marker) }, "an activity event holds request text")
    }
}
