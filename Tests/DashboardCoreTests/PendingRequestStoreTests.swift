import Foundation
import Testing
@testable import DashboardCore

@Suite struct PendingRequestStoreTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let key = "claude:s1"

    private func request(
        _ kind: RequestText.Kind, at offset: TimeInterval = 0, id: String = "s1", text: String = "t"
    ) -> RequestText {
        RequestText(provider: .claude, sessionId: id, observedAt: t0.addingTimeInterval(offset), kind: kind, text: text,
                    failure: kind == .failure ? .rateLimit : nil)
    }

    private func event(_ kind: SessionEvent.Kind, at offset: TimeInterval, subagent: Bool = false) -> SessionEvent {
        SessionEvent(provider: .claude, sessionId: "s1", project: "p", timestamp: t0.addingTimeInterval(offset),
                     kind: kind, isFromSubagent: subagent)
    }

    private func snapshot(_ state: SessionState, id: String = "s1") -> SessionSnapshot {
        SessionSnapshot(provider: .claude, sessionId: id, project: "p", state: state, lastAction: nil)
    }

    @Test func textShownOnlyWhileWaiting() {
        var store = PendingRequestStore()
        store.insert(request(.question))
        #expect(store.shown(for: [snapshot(.waiting(.question, since: t0))])[key]?.kind == .question)
        #expect(store.shown(for: [snapshot(.working(since: t0))]).isEmpty)
        #expect(store.shown(for: [snapshot(.waiting(.question, since: t0), id: "other")]).isEmpty)
        #expect(store.shown(for: []).isEmpty)
    }

    @Test func laterToolStartResolves() {
        var store = PendingRequestStore()
        store.insert(request(.permission))
        store.apply(event(.toolStarted("Bash"), at: 5))
        #expect(store.count == 0)
        for kind in [SessionEvent.Kind.promptSubmitted, .stopped, .interrupted, .failed, .started, .ended] {
            store.insert(request(.question, at: 10))
            store.apply(event(kind, at: 20))
            #expect(store.count == 0, "\(kind)")
        }
        store.insert(request(.question, at: 30))
        store.apply(event(.heartbeat, at: 40))
        store.apply(event(.toolStarted("Bash"), at: 25))
        #expect(store.count == 1)
    }

    @Test func olderTextNeverReplacesANewerOne() {
        var store = PendingRequestStore()
        let newer = request(.plan, at: 10, text: "newer")
        store.insert(newer)
        store.insert(request(.question, at: 5, text: "older, arrived late"))
        #expect(store.shown(for: [snapshot(.waiting(.plan, since: t0))])[key] == newer)

        let sameInstant = request(.permission, at: 10, text: "same instant")
        store.insert(sameInstant)
        #expect(store.shown(for: [snapshot(.waiting(.permission, since: t0))])[key] == sameInstant)
    }

    @Test func notificationDoesNotReplacePermissionText() {
        var store = PendingRequestStore()
        let permission = request(.permission, text: "ls")
        store.insert(permission)
        store.insert(request(.notification, at: 1, text: "Claude needs your permission"))
        #expect(store.shown(for: [snapshot(.waiting(.permission, since: t0))])[key] == permission)

        let newer = request(.question, at: 2, text: "newer")
        store.insert(newer)
        #expect(store.shown(for: [snapshot(.waiting(.question, since: t0))])[key] == newer)

        var onlyNotification = PendingRequestStore()
        onlyNotification.insert(request(.notification))
        let later = request(.notification, at: 1, text: "later")
        onlyNotification.insert(later)
        #expect(onlyNotification.shown(for: [snapshot(.waiting(.dialog, since: t0))])[key] == later)
    }

    @Test func textOlderThanAResolvingEventIsDropped() {
        var store = PendingRequestStore()
        store.apply(event(.toolStarted("Bash"), at: 10))
        store.insert(request(.question, at: 10))
        store.insert(request(.question, at: 9))
        #expect(store.count == 0)
        store.insert(request(.question, at: 11))
        #expect(store.count == 1)
    }

    @Test func subagentEventsDoNotResolve() {
        var store = PendingRequestStore()
        store.insert(request(.question))
        store.apply(event(.toolStarted("Read"), at: 5, subagent: true))
        store.apply(event(.stopped, at: 6, subagent: true))
        #expect(store.count == 1)
        store.insert(request(.permission, at: 1))
        #expect(store.count == 1)
    }

    @Test func failureShownOnlyWhileFailed() {
        var store = PendingRequestStore()
        store.insert(request(.failure))
        #expect(store.shown(for: [snapshot(.failed(since: t0))])[key]?.kind == .failure)
        #expect(store.shown(for: [snapshot(.waiting(.question, since: t0))]).isEmpty)
        #expect(store.shown(for: [snapshot(.idle(since: t0))]).isEmpty)
    }

    @Test func failureTextSurvivesItsOwnFailedEvent() {
        var eventFirst = PendingRequestStore()
        eventFirst.apply(event(.failed, at: 0))
        eventFirst.insert(request(.failure))
        #expect(eventFirst.shown(for: [snapshot(.failed(since: t0))])[key]?.kind == .failure)
        eventFirst.insert(request(.failure, at: -1, text: "older"))
        #expect(eventFirst.shown(for: [snapshot(.failed(since: t0))])[key]?.text == "t")

        var textFirst = PendingRequestStore()
        textFirst.insert(request(.failure))
        textFirst.apply(event(.failed, at: 0))
        textFirst.apply(event(.failed, at: 1))
        #expect(textFirst.shown(for: [snapshot(.failed(since: t0))])[key]?.kind == .failure)
    }

    @Test func failedEventStillResolvesOtherKinds() {
        var store = PendingRequestStore()
        store.insert(request(.permission))
        store.apply(event(.failed, at: 1))
        #expect(store.count == 0)
    }

    @Test func laterPromptRemovesFailureText() {
        var store = PendingRequestStore()
        store.apply(event(.failed, at: 0))
        store.insert(request(.failure))
        store.apply(event(.promptSubmitted, at: 5))
        #expect(store.count == 0)
        store.insert(request(.failure, at: 1))
        #expect(store.count == 0)
    }

    @Test func notificationDoesNotReplaceFailureText() {
        var store = PendingRequestStore()
        store.insert(request(.failure, text: "429"))
        store.insert(request(.notification, at: 1, text: "note"))
        #expect(store.shown(for: [snapshot(.failed(since: t0))])[key]?.text == "429")
    }

    @Test func evictionTiesBreakByKey() {
        let cap = AppConstants.pendingRequestCap
        var store = PendingRequestStore()
        for index in (0..<(cap + 2)).reversed() { store.insert(request(.permission, id: String(format: "s%03d", index))) }
        store.prune(at: t0)
        let sessions = (0..<(cap + 2)).map { snapshot(.waiting(.permission, since: t0), id: String(format: "s%03d", $0)) }
        let kept = store.shown(for: sessions)
        #expect(kept["claude:s000"] == nil && kept["claude:s001"] == nil)
        #expect(kept.count == cap)
    }

    @Test func pruneBoundsTheStore() {
        var store = PendingRequestStore()
        store.insert(request(.question, id: "old-request"))
        store.insert(request(.failure, id: "old-failure"))
        store.prune(at: t0.addingTimeInterval(AppConstants.finishedWaitExpiry + 1))
        #expect(store.count == 1)
        store.prune(at: t0.addingTimeInterval(AppConstants.blockedWaitExpiry + 1))
        #expect(store.count == 0)

        let cap = AppConstants.pendingRequestCap
        for index in 0..<(cap + 5) { store.insert(request(.permission, at: Double(index), id: "s\(index)")) }
        store.prune(at: t0.addingTimeInterval(Double(cap + 5)))
        #expect(store.count == cap)
        let sessions = (0..<(cap + 5)).map { snapshot(.waiting(.permission, since: t0), id: "s\($0)") }
        #expect(store.shown(for: sessions)["claude:s0"] == nil)
        #expect(store.shown(for: sessions)["claude:s\(cap + 4)"] != nil)

        var resolved = PendingRequestStore()
        resolved.apply(event(.stopped, at: 0))
        resolved.prune(at: t0.addingTimeInterval(AppConstants.recentSessionWindow + 1))
        resolved.insert(request(.question, at: -5))
        #expect(resolved.count == 1)
    }

    @Test func storeIsNotEncodable() {
        #expect(!(PendingRequestStore() is any Encodable))
    }
}
