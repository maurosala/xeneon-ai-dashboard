import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// A fake Keychain item, a fake token endpoint and a fake writer for `ClaudeTokenRenewer`. Fake tokens only: the real
/// Keychain, `security` and network are never touched.
final class FakeClaudeKeychain: Sendable {
    struct State {
        var json: Data
        var refreshOutcome: OAuthRefreshOutcome = .granted(
            OAuthTokenGrant(accessToken: "fake-access-2", expiresIn: 28800, refreshToken: "fake-refresh-2")
        )
        /// The item someone else (the CLI) writes right before the renewer's re-read, once.
        var renewedByOtherBeforeReread: Data?
        /// The writer reports the line as sent but the item does not change.
        var writeIsLost = false
        /// What the writer's preparation says: the account is readable and the item fits a transport.
        var canSave = true
        /// The writer sends nothing (`write` returns false).
        var writeIsRefused = false
        /// Time passed since `FakeClaudeKeychain.now`.
        var elapsed: TimeInterval = 0
        var prepares = 0
        var refreshGate: AsyncGate?
        var reads = 0
        var posts: [String] = []
        var writes: [Data] = []
    }

    static let now = Date(timeIntervalSince1970: 1_796_895_000)
    let state: Mutex<State>

    init(expiresIn seconds: TimeInterval, accessToken: String = "fake-access-1", refreshToken: String? = "fake-refresh-1") {
        state = Mutex(State(json: Self.item(accessToken: accessToken, refreshToken: refreshToken, expiresIn: seconds)))
    }

    static func item(accessToken: String, refreshToken: String?, expiresIn seconds: TimeInterval) -> Data {
        let expiresAt = Int64((now.timeIntervalSince1970 + seconds) * 1000)
        let refresh = refreshToken.map { #","refreshToken":"\#($0)""# } ?? ""
        return Data(#"{"claudeAiOauth":{"accessToken":"\#(accessToken)"\#(refresh),"expiresAt":\#(expiresAt),"scopes":["user:inference"],"subscriptionType":"max"},"extra":{"keep":true}}"#.utf8)
    }

    subscript<Value: Sendable>(_ keyPath: KeyPath<State, Value>) -> Value { state.withLock { $0[keyPath: keyPath] } }
    func set(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }

    var reader: ClaudeCredentialReader {
        ClaudeCredentialReader(run: { self.state.withLock { state in
            state.reads += 1
            if state.reads == 2, let other = state.renewedByOtherBeforeReread { state.json = other }
            return state.json
        } })
    }

    func makeRenewer() -> ClaudeTokenRenewer {
        let reader = reader
        return ClaudeTokenRenewer(
            readItem: { reader.readItem() },
            refresh: { refreshToken in
                let gate = self.state.withLock { $0.posts.append(refreshToken); return $0.refreshGate }
                await gate?.wait()
                return self[\.refreshOutcome]
            },
            prepare: { _ in
                self.state.withLock { state in
                    state.prepares += 1
                    return state.canSave ? KeychainWriteTarget(account: "example") : nil
                }
            },
            write: { json, _ in
                self.state.withLock { state in
                    guard !state.writeIsRefused else { return false }
                    state.writes.append(json)
                    if !state.writeIsLost { state.json = json }
                    return true
                }
            },
            now: { Self.now.addingTimeInterval(self[\.elapsed]) }
        )
    }

    var oauth: [String: Any] {
        let json = self[\.json]
        return ((try? JSONSerialization.jsonObject(with: json) as? [String: Any])?["claudeAiOauth"] as? [String: Any]) ?? [:]
    }
}

/// A gate a fake call waits on until the test opens it.
final class AsyncGate: Sendable {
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

struct ClaudeTokenRenewerTests {
    /// Expired: re-read, POST the refresh token, write the merged item, read it back, use the new token.
    @Test func renewsWritesAndReadsBack() async throws {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        let outcome = await keychain.makeRenewer().renew()

        #expect(keychain[\.posts] == ["fake-refresh-1"])
        #expect(keychain[\.writes].count == 1)
        #expect(keychain.oauth["accessToken"] as? String == "fake-access-2")
        #expect(keychain.oauth["refreshToken"] as? String == "fake-refresh-2")
        #expect(keychain.oauth["subscriptionType"] as? String == "max")
        let expected = ClaudeCredential(accessToken: "fake-access-2", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(28800))
        #expect(outcome == .renewed(expected))
        #expect(keychain[\.reads] == 2, "the re-read before the POST and the read back after the write")
    }

    /// The race guard: the CLI renewed the item meanwhile, so its fresh token is used and nothing is sent or written.
    @Test func usesATokenTheCLIAlreadyRenewed() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        let fresh = FakeClaudeKeychain.item(accessToken: "fake-access-cli", refreshToken: "fake-refresh-cli", expiresIn: 3600)
        keychain.set { $0.renewedByOtherBeforeReread = fresh; $0.reads = 1 }
        let outcome = await keychain.makeRenewer().renew()
        #expect(outcome == .renewed(ClaudeCredential(accessToken: "fake-access-cli", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(3600))))
        #expect(keychain[\.posts].isEmpty)
        #expect(keychain[\.writes].isEmpty)
    }

    /// Never a write on a failed renewal.
    @Test func failuresNeverWrite() async {
        let cases: [(OAuthRefreshOutcome, TokenRenewalOutcome)] = [
            (.rejected, .rejected), (.offline, .offline), (.failed(status: 418), .failed), (.failed(status: nil), .failed),
        ]
        for (answer, expected) in cases {
            let keychain = FakeClaudeKeychain(expiresIn: -60)
            keychain.set { $0.refreshOutcome = answer }
            #expect(await keychain.makeRenewer().renew() == expected)
            #expect(keychain[\.writes].isEmpty)
            #expect(keychain.oauth["accessToken"] as? String == "fake-access-1")
        }
    }

    /// C1: the item cannot be saved (no readable account, or too big for both transports): found before the POST, so
    /// the refresh token is never spent on a grant that could not be kept.
    @Test func cannotSaveIsFoundBeforeThePost() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        keychain.set { $0.canSave = false }
        #expect(await keychain.makeRenewer().renew() == .cannotSave)
        #expect(keychain[\.prepares] == 1)
        #expect(keychain[\.posts].isEmpty)
        #expect(keychain[\.writes].isEmpty)
    }

    /// No refresh token: nothing to send, the user must log in again.
    @Test func noRefreshTokenIsRejectedWithoutARequest() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60, refreshToken: nil)
        #expect(await keychain.makeRenewer().renew() == .rejected)
        #expect(keychain[\.posts].isEmpty)
    }

    private static let grantedCredential = ClaudeCredential(
        accessToken: "fake-access-2", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(28800)
    )

    /// C1 step 2: a grant arrived but the write did not take (the item reads back unchanged), or was not sent: the new
    /// token is used in memory (`renewedUnsaved`), never thrown away: the old refresh token is already spent.
    @Test func aGrantThatWasNotSavedIsStillUsed() async {
        for lost in [true, false] {
            let keychain = FakeClaudeKeychain(expiresIn: -60)
            keychain.set { if lost { $0.writeIsLost = true } else { $0.writeIsRefused = true } }
            #expect(await keychain.makeRenewer().renew() == .renewedUnsaved(Self.grantedCredential))
            #expect(keychain[\.writes].count == (lost ? 1 : 0))
            #expect(keychain.oauth["accessToken"] as? String == "fake-access-1")
        }
    }

    /// While the unsaved token is valid it is reused: no new POST with the spent refresh token.
    @Test func anUnsavedGrantIsReusedWithoutAnotherRequest() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        keychain.set { $0.writeIsLost = true }
        let renewer = keychain.makeRenewer()
        _ = await renewer.renew()
        keychain.set { $0.elapsed = 3600 }
        #expect(await renewer.renew() == .renewedUnsaved(Self.grantedCredential))
        #expect(keychain[\.posts] == ["fake-refresh-1"])
    }

    /// When the unsaved token is due, the next renewal sends the in-memory refresh token, never the old one; a grant
    /// without a new refresh token keeps the in-memory one. A later save that takes ends the in-memory state.
    @Test func theNextRenewalUsesTheInMemoryRefreshToken() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        keychain.set { $0.writeIsLost = true }
        let renewer = keychain.makeRenewer()
        _ = await renewer.renew()

        keychain.set {
            $0.elapsed = 28800
            $0.refreshOutcome = .granted(OAuthTokenGrant(accessToken: "fake-access-3", expiresIn: 28800, refreshToken: nil))
        }
        let third = ClaudeCredential(accessToken: "fake-access-3", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(57600))
        #expect(await renewer.renew() == .renewedUnsaved(third))

        keychain.set {
            $0.elapsed = 57600
            $0.writeIsLost = false
            $0.refreshOutcome = .granted(OAuthTokenGrant(accessToken: "fake-access-4", expiresIn: 28800, refreshToken: "fake-refresh-4"))
        }
        let fourth = ClaudeCredential(accessToken: "fake-access-4", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(86400))
        #expect(await renewer.renew() == .renewed(fourth))
        #expect(keychain[\.posts] == ["fake-refresh-1", "fake-refresh-2", "fake-refresh-2"])
        #expect(keychain.oauth["refreshToken"] as? String == "fake-refresh-4")
        #expect(keychain.oauth["subscriptionType"] as? String == "max")

        keychain.set { $0.elapsed = 86400 }
        _ = await renewer.renew()
        #expect(keychain[\.posts].last == "fake-refresh-4")
    }

    /// The Keychain item changed meanwhile (the user logged in again with `claude`): the in-memory grant is dropped
    /// and the item is used, its refresh token included.
    @Test func aChangedItemReplacesTheUnsavedGrant() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        keychain.set { $0.writeIsLost = true }
        let renewer = keychain.makeRenewer()
        _ = await renewer.renew()

        let login = FakeClaudeKeychain.item(accessToken: "fake-access-login", refreshToken: "fake-refresh-login", expiresIn: 3600)
        keychain.set { $0.json = login; $0.writeIsLost = false }
        let fresh = ClaudeCredential(accessToken: "fake-access-login", expiresAt: FakeClaudeKeychain.now.addingTimeInterval(3600))
        #expect(await renewer.renew() == .renewed(fresh))

        keychain.set { $0.elapsed = 3600 }
        _ = await renewer.renew()
        #expect(keychain[\.posts] == ["fake-refresh-1", "fake-refresh-login"])
    }

    /// Single flight: renewals asked while one runs join it: one POST, one write.
    @Test func concurrentRenewalsShareOneRequest() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        let gate = AsyncGate()
        keychain.set { $0.refreshGate = gate }
        let renewer = keychain.makeRenewer()
        async let first = renewer.renew()
        async let second = renewer.renew()
        try? await Task.sleep(for: .milliseconds(50))
        gate.open()
        let outcomes = await [first, second]
        #expect(keychain[\.posts].count == 1)
        #expect(keychain[\.writes].count == 1)
        #expect(outcomes[0] == outcomes[1])
    }

    /// A caller cancelled while the POST is in flight does not cut the renewal: a rotated refresh token is never lost
    /// between the answer and the write.
    @Test func cancellingTheCallerStillWrites() async {
        let keychain = FakeClaudeKeychain(expiresIn: -60)
        let gate = AsyncGate()
        keychain.set { $0.refreshGate = gate }
        let renewer = keychain.makeRenewer()
        let caller = Task { await renewer.renew() }
        try? await Task.sleep(for: .milliseconds(50))
        caller.cancel()
        gate.open()
        _ = await caller.value
        #expect(keychain[\.writes].count == 1)
        #expect(keychain.oauth["accessToken"] as? String == "fake-access-2")
    }
}
