import Foundation

/// Renews Claude Code's OAuth token the way Claude Code does, at most one renewal at a time.
///
/// One attempt: re-read the Keychain item (the race guard: when someone else, the CLI, already renewed it and it is no
/// longer due, that token is used and nothing is sent); check that the item can be written back (`prepare`, C1: if not,
/// `.cannotSave` and nothing is sent); POST its refresh token (`refresh`); merge the answer into the
/// item's JSON (`ClaudeTokenRefreshPolicy.merged`) and write it (`write`); read the item back and use the new token
/// only if it is there. A failed or refused answer never writes. No token is logged, kept or put in an error.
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
        guard let item = await readItem() else { return .failed }
        guard ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: item.credential.expiresAt, now: now()) else {
            return .renewed(item.credential)
        }
        guard let refreshToken = item.refreshToken else { return .rejected }
        guard let target = await prepare(item.json.count) else { return .cannotSave }
        switch await refresh(refreshToken) {
        case .rejected: return .rejected
        case .offline: return .offline
        case .failed: return .failed
        case .granted(let grant): return await store(grant, into: item, at: target)
        }
    }

    /// Writes the merged item and reads it back: the new token is used only once the Keychain holds it.
    private func store(_ grant: OAuthTokenGrant, into item: ClaudeCredentialItem,
                       at target: KeychainWriteTarget) async -> TokenRenewalOutcome {
        guard let merged = ClaudeTokenRefreshPolicy.merged(item.json, with: grant, now: now()),
              await write(merged, target),
              let written = await readItem(), written.credential.accessToken == grant.accessToken else { return .failed }
        return .renewed(written.credential)
    }
}
