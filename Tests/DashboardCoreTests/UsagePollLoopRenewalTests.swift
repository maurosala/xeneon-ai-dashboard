import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Part B through `UsagePollLoop`: when the usage poll renews the Claude Code token, and what it shows when it cannot.
/// Fakes only. `sleep` passes the wake delay and hangs on every other wait, so each start, `pollNow` or `wake` is
/// one poll.
private final class RenewalFakes: Sendable {
    struct State {
        var now = FakeClaudeKeychain.now
        var credential: ClaudeCredential?
        var renewals: [TokenRenewalOutcome] = []
        var renews = 0
        var fetchedTokens: [String] = []
        var statuses: [UsagePollStatus] = []
    }

    let state: Mutex<State>

    init(expiresIn seconds: TimeInterval) {
        state = Mutex(State(credential: Self.credential("fake-access-1", expiresIn: seconds)))
    }

    static func credential(_ token: String, expiresIn seconds: TimeInterval) -> ClaudeCredential {
        ClaudeCredential(accessToken: token, expiresAt: FakeClaudeKeychain.now.addingTimeInterval(seconds))
    }

    subscript<Value: Sendable>(_ keyPath: KeyPath<State, Value>) -> Value { state.withLock { $0[keyPath: keyPath] } }
    func set(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }

    /// `renew` scripted from `renewals` unless given.
    func makeLoop(
        isEnabled: Bool = true, read: UsagePollLoop.Read? = nil, renew: UsagePollLoop.Renew? = nil
    ) -> UsagePollLoop {
        UsagePollLoop(
            isEnabled: isEnabled,
            read: read ?? { self[\.credential] },
            fetch: { token, _ in
                self.set { $0.fetchedTokens.append(token) }
                return .limits(ProviderLimits(provider: .claude, fiveHour: nil, weekly: nil, observedAt: FakeClaudeKeychain.now))
            },
            apply: { _ in true },
            sleep: { delay in
                if delay != AppConstants.usageWakePollDelay { try await Task.sleep(for: .seconds(3600)) }
            },
            now: { self[\.now] },
            onStatus: { status in self.set { $0.statuses.append(status) } },
            renew: renew ?? {
                self.state.withLock { state in
                    state.renews += 1
                    return state.renewals.isEmpty ? .failed : state.renewals.removeFirst()
                }
            }
        )
    }

    /// Waits until `count` statuses were published (each poll publishes one), bounded.
    func waitForStatuses(_ count: Int) async -> [UsagePollStatus] {
        for _ in 0..<500 where self[\.statuses].count < count {
            try? await Task.sleep(for: .milliseconds(2))
        }
        return self[\.statuses]
    }
}

struct UsagePollLoopRenewalTests {
    /// An expired token: renewed (re-read, POST, write, read back), then the usage GET goes out with the new token.
    @Test func expiredTokenIsRenewedWrittenAndUsed() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        let fakes = RenewalFakes(expiresIn: 0)
        let renewer = keychain.makeRenewer()
        let reader = keychain.reader
        let loop = fakes.makeLoop(read: { reader.read() }, renew: { await renewer.renew() })
        await loop.start()

        #expect(await fakes.waitForStatuses(1) == [.updated(at: FakeClaudeKeychain.now)])
        #expect(keychain[\.posts] == ["fake-refresh-1"])
        #expect(keychain[\.writes].count == 1)
        #expect(keychain.oauth["accessToken"] as? String == "fake-access-2")
        #expect(fakes[\.fetchedTokens] == ["fake-access-2"])
        await loop.stop()
    }

    /// A fresh token is never renewed; one about to expire (within 5 minutes) is.
    @Test func renewsOnlyWhenExpiredOrAboutTo() async {
        let fresh = RenewalFakes(expiresIn: AppConstants.claudeTokenRefreshMargin + 1)
        let freshLoop = fresh.makeLoop()
        await freshLoop.start()
        #expect(await fresh.waitForStatuses(1) == [.updated(at: FakeClaudeKeychain.now)])
        #expect(fresh[\.renews] == 0)
        await freshLoop.stop()

        let soon = RenewalFakes(expiresIn: AppConstants.claudeTokenRefreshMargin - 1)
        soon.set { $0.renewals = [.renewed(RenewalFakes.credential("fake-access-2", expiresIn: 28800))] }
        let soonLoop = soon.makeLoop()
        await soonLoop.start()
        #expect(await soon.waitForStatuses(1) == [.updated(at: FakeClaudeKeychain.now)])
        #expect(soon[\.renews] == 1)
        #expect(soon[\.fetchedTokens] == ["fake-access-2"])
        await soonLoop.stop()
    }

    /// A token still valid whose renewal failed is still used until it expires.
    @Test func validTokenIsUsedWhenItsRenewalFails() async {
        let fakes = RenewalFakes(expiresIn: 120)
        fakes.set { $0.renewals = [.offline] }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await fakes.waitForStatuses(1) == [.updated(at: FakeClaudeKeychain.now)])
        #expect(fakes[\.fetchedTokens] == ["fake-access-1"])
        await loop.stop()
    }

    /// `invalid_grant`: "accesso da rinnovare", no usage request, and no new attempt until the item changes.
    @Test func rejectedRenewalStopsUntilTheItemChanges() async {
        let fakes = RenewalFakes(expiresIn: -60)
        fakes.set { $0.renewals = [.rejected, .rejected] }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await fakes.waitForStatuses(1) == [.refreshRejected])
        #expect(fakes[\.renews] == 1)

        fakes.set { $0.now = $0.now.addingTimeInterval(AppConstants.claudeTokenRefreshBackoff * 4) }
        await loop.pollNow()
        #expect(await fakes.waitForStatuses(2) == [.refreshRejected, .refreshRejected])
        await loop.wake()
        #expect(await fakes.waitForStatuses(3) == [.refreshRejected, .refreshRejected, .refreshRejected])
        #expect(fakes[\.renews] == 1, "not even after a wake")
        #expect(fakes[\.fetchedTokens].isEmpty)

        // The item changed (another expiry): tried again.
        fakes.set { $0.credential = RenewalFakes.credential("fake-access-other", expiresIn: -30) }
        await loop.pollNow()
        #expect(await fakes.waitForStatuses(4) == [.refreshRejected, .refreshRejected, .refreshRejected, .refreshRejected])
        #expect(fakes[\.renews] == 2)
        await loop.stop()
    }

    /// A failed renewal: no new attempt for 15 minutes, except after a wake; offline and unrecognized as statuses.
    @Test func failedRenewalBacksOffExceptAfterWake() async {
        let fakes = RenewalFakes(expiresIn: -60)
        fakes.set { $0.renewals = [.offline, .failed, .offline] }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await fakes.waitForStatuses(1) == [.offline])

        fakes.set { $0.now = $0.now.addingTimeInterval(AppConstants.claudeTokenRefreshBackoff - 1) }
        await loop.pollNow()
        #expect(await fakes.waitForStatuses(2) == [.offline, .offline])
        #expect(fakes[\.renews] == 1, "still backing off")

        fakes.set { $0.now = $0.now.addingTimeInterval(1) }
        await loop.pollNow()
        #expect(await fakes.waitForStatuses(3) == [.offline, .offline, .unrecognized])
        #expect(fakes[\.renews] == 2)

        await loop.wake()
        #expect(await fakes.waitForStatuses(4) == [.offline, .offline, .unrecognized, .offline])
        #expect(fakes[\.renews] == 3, "a wake ends the back-off")
        #expect(fakes[\.fetchedTokens].isEmpty)
        #expect(AppConstants.claudeTokenRefreshBackoff == 15 * 60)
        await loop.stop()
    }

    /// C1: an item that cannot be saved: "impossibile salvare", no usage request, backed off like a failure.
    @Test func cannotSaveShowsItsStatusAndBacksOff() async {
        let fakes = RenewalFakes(expiresIn: -60)
        fakes.set { $0.renewals = [.cannotSave] }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await fakes.waitForStatuses(1) == [.cannotSave])
        await loop.pollNow()
        #expect(await fakes.waitForStatuses(2) == [.cannotSave, .cannotSave])
        #expect(fakes[\.renews] == 1)
        #expect(fakes[\.fetchedTokens].isEmpty)
        await loop.stop()
    }

    /// C1 step 2: a renewed token that could not be saved is still used for the usage GET; the status says so, with
    /// the time of the update.
    @Test func unsavedRenewalIsUsedAndShown() async {
        let fakes = RenewalFakes(expiresIn: -60)
        fakes.set { $0.renewals = [.renewedUnsaved(RenewalFakes.credential("fake-access-2", expiresIn: 28800))] }
        let loop = fakes.makeLoop()
        await loop.start()
        #expect(await fakes.waitForStatuses(1) == [.tokenUnsaved(updatedAt: FakeClaudeKeychain.now)])
        #expect(fakes[\.fetchedTokens] == ["fake-access-2"])
        await loop.stop()
    }

    /// Minor 1: a poll cancelled (pollNow) while its renewal fails still records the failure: the next poll backs off
    /// instead of renewing again.
    @Test func cancelledPollStillRecordsAFailedRenewal() async {
        let fakes = RenewalFakes(expiresIn: -60)
        let gate = AsyncGate()
        let loop = fakes.makeLoop(renew: {
            let first = fakes.state.withLock { state in
                state.renews += 1
                return state.renews == 1
            }
            if first { await gate.wait() }
            return .offline
        })
        await loop.start()
        for _ in 0..<500 where fakes[\.renews] == 0 { try? await Task.sleep(for: .milliseconds(2)) }
        await loop.pollNow()
        gate.open()
        #expect(await fakes.waitForStatuses(1) == [.offline])
        #expect(fakes[\.renews] == 1, "the cancelled poll's failure holds the back-off")
        await loop.stop()
    }

    /// The Anthropic toggle off: no read, so no renewal.
    @Test func noRenewalWhileDisabled() async {
        let fakes = RenewalFakes(expiresIn: -60)
        let loop = fakes.makeLoop(isEnabled: false)
        await loop.start()
        await loop.pollNow()
        await loop.wake()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(fakes[\.renews] == 0)
        #expect(fakes[\.statuses].isEmpty)
        await loop.stop()
    }
}

/// The renewal gate alone: back-off after a failure, wake ends it, a refusal holds until the credential changes.
struct TokenRefreshScheduleTests {
    private let now = FakeClaudeKeychain.now
    private let expired = RenewalFakes.credential("fake-access-1", expiresIn: -60)

    @Test func backOffAndRefusal() {
        var schedule = TokenRefreshSchedule()
        #expect(schedule.decision(for: expired, now: now) == .renew)
        schedule.record(.offline, credential: expired, now: now)
        #expect(schedule.decision(for: expired, now: now.addingTimeInterval(AppConstants.claudeTokenRefreshBackoff - 1)) == .hold(.offline))
        #expect(schedule.decision(for: expired, now: now.addingTimeInterval(AppConstants.claudeTokenRefreshBackoff)) == .renew)
        schedule.wake()
        #expect(schedule.decision(for: expired, now: now) == .renew)

        schedule.record(.rejected, credential: expired, now: now)
        schedule.wake()
        #expect(schedule.decision(for: expired, now: now.addingTimeInterval(86_400)) == .hold(.rejected))
        let other = RenewalFakes.credential("fake-access-other", expiresIn: -30)
        #expect(schedule.decision(for: other, now: now) == .renew)

        schedule.record(.renewed(other), credential: other, now: now)
        #expect(schedule.decision(for: expired, now: now) == .renew)
    }
}
