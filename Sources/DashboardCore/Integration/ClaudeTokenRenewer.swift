import Foundation

/// Renews Claude Code's OAuth token the way Claude Code does, at most one renewal at a time.
///
/// One attempt: re-read the Keychain item (the race guard: when someone else, the CLI, already renewed it and it is no
/// longer due, that token is used and nothing is sent); check that the item can be written back (`prepare`, C1: if not,
/// `.cannotSave` and nothing is sent); POST its refresh token (`refresh`); merge the answer into the
/// item's JSON (`ClaudeTokenRefreshPolicy.merged`) and write it (`write`); read the item back and use the new token
/// only if it is there. A failed or refused answer never writes. No token is logged, written to a file or put in an
/// error.
///
/// - A grant that could not be saved (write not sent or not taken, read-back failed; C1, Mauro's ruling over "use only
///   after read-back"): the new token is used from memory (`renewedUnsaved`) and kept in this actor only. Until the
///   Keychain item changes, later renewals reuse it while valid and then send its refresh token, never the item's spent
///   one; each later grant is again written back, and one that takes ends the in-memory state.
/// - The item changed meanwhile (another credential: the user logged in again, or a write took after all): the
///   in-memory grant is dropped and the item is used.
///
/// - Single flight: a `renew()` that arrives while one runs joins it.
/// - The attempt runs in its own task: a caller cancelled mid-way (the usage poll restarting) never cuts it between
///   the answer and the write, so a rotated refresh token is not lost.
public actor ClaudeTokenRenewer {
    public typealias ReadItem = @Sendable () async -> ClaudeCredentialItem?
    public typealias Refresh = @Sendable (_ refreshToken: String) async -> OAuthRefreshOutcome
    /// Before the POST: where the item of this size will be written, nil when it cannot be.
    public typealias Prepare = @Sendable (_ itemSize: Int) async -> KeychainWriteTarget?
    /// Writes the merged JSON; false when nothing was sent.
    public typealias Write = @Sendable (_ json: Data, _ target: KeychainWriteTarget) async -> Bool

    private let readItem: ReadItem
    private let refresh: Refresh
    private let prepare: Prepare
    private let write: Write
    private let now: @Sendable () -> Date
    private var inFlight: Task<TokenRenewalOutcome, Never>?
    private var unsaved: UnsavedGrant?

    public init(readItem: @escaping ReadItem, refresh: @escaping Refresh, prepare: @escaping Prepare,
                write: @escaping Write, now: @escaping @Sendable () -> Date = { Date() }) {
        self.readItem = readItem
        self.refresh = refresh
        self.prepare = prepare
        self.write = write
        self.now = now
    }

    public func renew() async -> TokenRenewalOutcome {
        if let inFlight { return await inFlight.value }
        let attempt = Task { await self.attempt() }
        inFlight = attempt
        let outcome = await attempt.value
        inFlight = nil
        return outcome
    }

    private func attempt() async -> TokenRenewalOutcome {
        guard let item = await readItem() else { return unsaved.map { .renewedUnsaved($0.credential) } ?? .failed }
        if unsaved?.base != item.credential { unsaved = nil }
        let current = unsaved?.credential ?? item.credential
        guard ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: current.expiresAt, now: now()) else {
            return unsaved == nil ? .renewed(current) : .renewedUnsaved(current)
        }
        guard let refreshToken = unsaved?.refreshToken ?? item.refreshToken else { return .rejected }
        guard let target = await prepare(item.json.count) else { return .cannotSave }
        switch await refresh(refreshToken) {
        case .rejected: return .rejected
        case .offline: return .offline
        case .failed: return .failed
        case .granted(let answer):
            // A grant without a new refresh token leaves the one just sent valid.
            let grant = OAuthTokenGrant(accessToken: answer.accessToken, expiresIn: answer.expiresIn,
                                        refreshToken: answer.refreshToken ?? refreshToken)
            return await store(grant, into: item, at: target)
        }
    }

    /// Writes the merged item and reads it back: saved once the Keychain holds the new token; otherwise the grant is
    /// kept in memory and used (`renewedUnsaved`).
    private func store(_ grant: OAuthTokenGrant, into item: ClaudeCredentialItem,
                       at target: KeychainWriteTarget) async -> TokenRenewalOutcome {
        let grantedAt = now()
        if let merged = ClaudeTokenRefreshPolicy.merged(item.json, with: grant, now: grantedAt),
           await write(merged, target),
           let written = await readItem(), written.credential.accessToken == grant.accessToken {
            unsaved = nil
            return .renewed(written.credential)
        }
        let credential = ClaudeCredential(accessToken: grant.accessToken,
                                          expiresAt: grantedAt.addingTimeInterval(grant.expiresIn))
        unsaved = UnsavedGrant(base: item.credential, credential: credential, refreshToken: grant.refreshToken)
        return .renewedUnsaved(credential)
    }
}
