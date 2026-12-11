import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// A gate a fake call waits on, ignoring cancellation, until the test opens it.
private final class Gate: Sendable {
    private let state = Mutex<(isOpen: Bool, waiters: [CheckedContinuation<Void, Never>])>((false, []))

    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.withLock { state in
                if !state.isOpen { state.waiters.append(continuation) }
                return state.isOpen
            }
            if isOpen { continuation.resume() }
        }
    }

    func open() {
        let waiters = state.withLock { state in
            state.isOpen = true
            defer { state.waiters = [] }
            return state.waiters
        }
        waiters.forEach { $0.resume() }
    }
}

/// Fake closures for `UsagePollLoop`: counters, scripted outcomes and a sleep the test controls.
/// `sleep` records the delay; it returns at once while `sleepsToPass` > 0, otherwise it waits until cancelled.
private final class Fakes: Sendable {
    struct State {
        var credential: ClaudeCredential?
        var outcomes: [UsageFetchOutcome] = []
        var applyResult = true
        var sleepsToPass = 0
        var fetchGate: Gate?
        /// Fetch waits (cancellable) for a long time, then still answers: a reply that lands as the poll is cancelled.
        var fetchHangsUntilCancelled = false
        /// What `now` returns; tests move it forward.
        var clock = Fakes.now

        var reads = 0
        var fetches = 0
        var applies = 0
        var delays: [TimeInterval] = []
        var statuses: [UsagePollStatus] = []
        var active = 0
        var maxActive = 0
    }

    static let now = Date(timeIntervalSince1970: 1_796_736_945)
    static let limits = ProviderLimits(provider: .claude, fiveHour: nil, weekly: nil, observedAt: now)
    static let hang: Duration = .seconds(3600)

    let state: Mutex<State>

    init(credential: ClaudeCredential? = Fakes.credential(expiresIn: 3600), outcomes: [UsageFetchOutcome] = []) {
        state = Mutex(State(credential: credential, outcomes: outcomes))
    }

    static func credential(expiresIn seconds: TimeInterval) -> ClaudeCredential {
        ClaudeCredential(accessToken: "t", expiresAt: now.addingTimeInterval(seconds))
    }

    subscript<Value: Sendable>(_ keyPath: KeyPath<State, Value>) -> Value {
        state.withLock { state -> Value in state[keyPath: keyPath] }
    }

    func set(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }

    func makeLoop(isEnabled: Bool = true) -> UsagePollLoop {
        UsagePollLoop(
            isEnabled: isEnabled,
            read: { self.read() },
            fetch: { _, _ in await self.fetch() },
            apply: { _ in self.apply() },
            sleep: { try await self.sleep($0) },
            now: { self[\.clock] },
            onStatus: { status in self.set { $0.statuses.append(status) } }
        )
    }

    private func enter() { set { $0.active += 1; $0.maxActive = max($0.maxActive, $0.active) } }
    private func leave() { set { $0.active -= 1 } }

    private func read() -> ClaudeCredential? {
        enter()
        defer { leave() }
        return state.withLock { $0.reads += 1; return $0.credential }
    }

    private func fetch() async -> UsageFetchOutcome {
        enter()
        defer { leave() }
        let (gate, hangs) = state.withLock { state in
            state.fetches += 1
            return (state.fetchGate, state.fetchHangsUntilCancelled)
        }
        await gate?.wait()
        if hangs { try? await Task.sleep(for: Self.hang) }
        return state.withLock { $0.outcomes.isEmpty ? .limits(Self.limits) : $0.outcomes.removeFirst() }
    }

    private func apply() -> Bool {
        state.withLock { $0.applies += 1; return $0.applyResult }
    }

    private func sleep(_ delay: TimeInterval) async throws {
        let passes = state.withLock { state in
            state.delays.append(delay)
            guard state.sleepsToPass > 0 else { return false }
            state.sleepsToPass -= 1
            return true
        }
        if !passes { try await Task.sleep(for: Self.hang) }
    }
}

/// Polls `condition` every few milliseconds, for up to about a second.
private func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<500 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(2))
    }
    return condition()
}

/// Lets the loop run for a moment, to check that something did NOT happen.
private func settle() async {
    try? await Task.sleep(for: .milliseconds(50))
}

struct UsagePollLoopTests {
    /// A Claude turn that ended once the minimum interval has passed since the last request: asked at once.
    @Test func turnEndPollsAtOnceAfterTheMinimumInterval() async {
        let fakes = Fakes()
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        fakes.set { $0.clock = Fakes.now.addingTimeInterval(AppConstants.usageTurnEndMinInterval + 30) }
        await loop.turnEnded()
        #expect(await eventually { fakes[\.fetches] == 2 && fakes[\.delays].count == 2 })
        #expect(fakes[\.delays] == [AppConstants.usagePollInterval, AppConstants.usagePollInterval])
        await loop.stop()
    }

    /// Soon after a request the turn end waits until the minimum interval has passed: at most one request a minute.
    @Test func turnEndSoonAfterARequestWaitsForTheMinimumInterval() async {
        let fakes = Fakes()
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        fakes.set { $0.clock = Fakes.now.addingTimeInterval(20) }
        await loop.turnEnded()
        #expect(await eventually { fakes[\.delays].count == 2 })
        #expect(fakes[\.delays].last == AppConstants.usageTurnEndMinInterval - 20)
        #expect(fakes[\.fetches] == 1)
        await loop.turnEnded()
        await settle()
        #expect(fakes[\.delays].count == 2, "a poll already due sooner is kept")
        await loop.stop()
    }

    /// While the schedule backs off (errors, 429) a turn end asks nothing: the backoff holds.
    @Test func turnEndDoesNothingWhileBackingOff() async {
        let fakes = Fakes(outcomes: [.failed])
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.delays] == [AppConstants.usagePollInterval * AppConstants.usagePollBackoffFactor])
        fakes.set { $0.clock = Fakes.now.addingTimeInterval(AppConstants.usageTurnEndMinInterval + 30) }
        await loop.turnEnded()
        await settle()
        #expect(fakes[\.fetches] == 1)
        #expect(fakes[\.delays].count == 1)
        await loop.stop()
    }

    @Test func turnEndDoesNothingWhenDisabledOrStopped() async {
        let fakes = Fakes()
        let disabled = fakes.makeLoop(isEnabled: false)
        await disabled.start()
        await disabled.turnEnded()
        let stopped = fakes.makeLoop()
        await stopped.turnEnded()
        await settle()
        #expect(fakes[\.reads] == 0)
        await disabled.stop()
    }

    @Test func disabledNeverReadsTheCredential() async {
        let fakes = Fakes()
        let loop = fakes.makeLoop(isEnabled: false)
        await loop.start()
        await loop.pollNow()
        await loop.wake()
        await settle()
        #expect(fakes[\.reads] == 0)
        #expect(fakes[\.fetches] == 0)
        await loop.stop()
    }

    @Test func enabledPollsOnceImmediately() async {
        let fakes = Fakes()
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.reads] == 1)
        #expect(fakes[\.fetches] == 1)
        #expect(fakes[\.applies] == 1)
        #expect(fakes[\.statuses] == [.updated(at: Fakes.now)])
        #expect(fakes[\.delays] == [AppConstants.usagePollInterval])
        await loop.stop()
    }

    @Test func cancelledDuringFetchRecordsNothing() async {
        let fakes = Fakes()
        fakes.set { $0.fetchHangsUntilCancelled = true }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.fetches] == 1 })
        await loop.stop()
        await settle()
        #expect(fakes[\.applies] == 0)
        #expect(!fakes[\.statuses].contains(.updated(at: Fakes.now)))
        #expect(fakes[\.delays].isEmpty)
    }

    @Test func pollNowDuringAFetchNeverOverlaps() async {
        let fakes = Fakes()
        let gate = Gate()
        fakes.set { $0.fetchGate = gate }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.fetches] == 1 })
        await loop.pollNow()
        await settle()
        #expect(fakes[\.reads] == 1, "the new poll waits for the cancelled one to finish")
        gate.open()
        #expect(await eventually { fakes[\.fetches] == 2 && fakes[\.delays].count == 1 })
        #expect(fakes[\.maxActive] == 1)
        #expect(fakes[\.applies] == 1, "the cancelled poll's answer is dropped")
        await loop.stop()
    }

    @Test func storeFailureIsNotAnUpdate() async {
        let fakes = Fakes()
        fakes.set { $0.applyResult = false }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.applies] == 1)
        #expect(!fakes[\.statuses].contains(.updated(at: Fakes.now)))
        await loop.stop()
    }

    @Test func expiredCredentialIsNotSent() async {
        let fakes = Fakes(credential: Fakes.credential(expiresIn: -1))
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.fetches] == 0)
        #expect(fakes[\.statuses] == [.tokenExpired])
        await loop.stop()
    }

    @Test func missingCredential() async {
        let fakes = Fakes(credential: nil)
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.fetches] == 0)
        #expect(fakes[\.statuses] == [.tokenMissing])
        await loop.stop()
    }

    @Test func unauthorizedWaitsForARenewedToken() async {
        let fakes = Fakes(outcomes: [.unauthorized])
        fakes.set { $0.sleepsToPass = 1 }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 2 })
        #expect(fakes[\.reads] == 2)
        #expect(fakes[\.fetches] == 1, "same expiresAt: no request")
        #expect(fakes[\.statuses] == [.unauthorized, .unauthorized])

        fakes.set { $0.credential = Fakes.credential(expiresIn: 7200) }
        await loop.pollNow()
        #expect(await eventually { fakes[\.fetches] == 2 && fakes[\.delays].count == 3 })
        #expect(fakes[\.statuses].last == .updated(at: Fakes.now))
        await loop.stop()
    }

    @Test func networkErrorAfterSuccessIsOfflineAndBacksOff() async {
        let fakes = Fakes(outcomes: [.limits(Fakes.limits), .retryLater])
        fakes.set { $0.sleepsToPass = 1 }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 2 })
        #expect(fakes[\.delays] == [AppConstants.usagePollInterval, 600])
        #expect(fakes[\.statuses] == [.updated(at: Fakes.now), .offline])
        await loop.stop()
    }

    @Test(arguments: [(UsageFetchOutcome.failed, UsagePollStatus.unrecognized),
                      (.rateLimited(retryAfter: nil), .offline)])
    func failureStatus(outcome: UsageFetchOutcome, status: UsagePollStatus) async {
        let fakes = Fakes(outcomes: [outcome])
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.statuses] == [status])
        await loop.stop()
    }

    // MARK: M2 — wake delay and one quick retry

    @Test func firstNetworkErrorAfterStartRetriesOnceQuickly() async {
        let fakes = Fakes(outcomes: [.retryLater, .retryLater, .retryLater])
        fakes.set { $0.sleepsToPass = 2 }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 3 })
        #expect(fakes[\.delays] == [AppConstants.usageFirstErrorRetryDelay, 600, 1200])
        #expect(fakes[\.statuses] == [.offline, .offline, .offline])
        await loop.stop()
    }

    @Test func rateLimitIsNeverRetriedQuickly() async {
        let fakes = Fakes(outcomes: [.rateLimited(retryAfter: 900)])
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        #expect(fakes[\.delays] == [900])
        await loop.stop()
    }

    @Test func wakeWaitsThenPollsAndArmsTheQuickRetry() async {
        let fakes = Fakes(outcomes: [.limits(Fakes.limits), .retryLater])
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        fakes.set { $0.sleepsToPass = 1 }
        await loop.wake()
        #expect(await eventually { fakes[\.delays].count == 3 })
        #expect(fakes[\.delays] == [AppConstants.usagePollInterval, AppConstants.usageWakePollDelay,
                                    AppConstants.usageFirstErrorRetryDelay])
        #expect(fakes[\.reads] == 2)
        await loop.stop()
    }

    // MARK: Toggle

    @Test func disablingStopsAndReportsDisabledEnablingPollsAgain() async {
        let fakes = Fakes()
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await eventually { fakes[\.delays].count == 1 })
        await loop.setEnabled(false)
        #expect(fakes[\.statuses].last == .disabled)
        await loop.pollNow()
        await settle()
        #expect(fakes[\.reads] == 1)

        await loop.setEnabled(true)
        #expect(await eventually { fakes[\.reads] == 2 && fakes[\.delays].count == 2 })
        #expect(fakes[\.statuses].suffix(2) == [.waiting, .updated(at: Fakes.now)])
        await loop.stop()
    }
}
