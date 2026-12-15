import Foundation

/// Reads the Codex quotas from a `codex app-server` it starts and owns (`CodexAppServerConnection`), and hands each
/// outcome to `apply` (the app: `DashboardEngine.applyCodexQuota`).
///
/// - `readNow()`: connect if needed (the binary from `locate`; none gives `.binaryMissing`); `account/read`
///   `{"refreshToken":false}` on each new connection, and again at each read while the account has no subscription
///   quota (so a later sign-in is noticed); a non-ChatGPT account gives `.account` and stops there; otherwise
///   `account/rateLimits/read` `{"excludeResetCreditDetails":true}` gives `.limits`, or `.failure`. A result that
///   decodes but has no five-hour or weekly window to show (null windows, other durations, no reset time) is no
///   failure: it gives `.account(.chatgpt)` (ready, no reading stored), so the last reading ages normally.
/// - Notifications: `account/rateLimits/updated` merges into the last snapshot (absent or null windows keep their
///   value) and applies `.limits`; `account/updated` reads the account again.
/// - Serialized: every piece of work (read, notification, suspend) runs alone, in arrival order (`enqueue`), so at
///   most one connection starts at a time, no request goes out before `start()` returned and one read is in flight.
///   A `readNow()` that arrives while a read is queued or running joins it: no second read, no second connection.
/// - `suspend()` waits for the queued work; `shutDown()` (quitting) does not: it closes the server at once, bounded
///   by the connection's close sequence, and nothing is applied or started after it.
/// - Failures: a broken exchange (launch, handshake, exit, timeout, unreadable line) drops the connection, so the next
///   read starts a new server. So does any other failed read (an RPC error or an undecodable result of `account/read`
///   or `account/rateLimits/read`): a server keeps the sign-in it started with, and after a new `codex login` it fails
///   with 401 ("invalidated oauth token") for as long as it runs, while a new one reads the current token. The backoff
///   bounds the restarts. An RPC error on `thread/read` keeps the connection. A server that exited while idle is
///   dropped when the next read begins, so that read starts a new one instead of failing. `.unsupportedFormat` (an unsupported
///   version) only ever comes from decoding a request's result; the connection's own `.unsupportedFormat` (a bad line
///   anywhere on the stream fails the pending request) becomes `.unreadableStream`, transient.
/// - `failures` counts consecutive `.failure`s, for the backoff; any other outcome resets it, `.binaryMissing`
///   included (a definite answer, cheap to ask again).
/// - A failure never applies `.limits`: the engine keeps the last reading, which ages under the stale rules.
/// - Thread names (session titles): after each read, while the connection is live, every Codex session the app has no
///   name for (`untitledThreads`) is asked with `thread/read` `{"threadId":…,"includeTurns":false}`, as
///   `TitleLookupLedger` (`TitleLookupPolicy.codexThreadNames`) allows. A name goes to `applyThreadNames` and ends the
///   asking, as an RPC error does (fallback, nothing applied). A null name falls back and is asked again at later
///   reads, up to `codexThreadNameMaxEmptyAnswers` times and `titleLookupWindow` after the service first saw the id
///   (I1). A broken exchange drops the connection and stops the round; after `codexThreadNameMaxFailures` of them the
///   id is no longer asked (M1). `thread/name/updated` applies at once, but only for renames made through this
///   connection: a rename made in Codex goes through Codex's own server. So the sessions shown (`heldThreads`) past
///   their first lookup are asked again at every read (`ThreadNameRefresh`), and a name that differs from the last one
///   is applied (null takes it away); an RPC error, an unknown shape or a broken exchange stops asking that thread. No
///   server is ever started for names, and only `name` is read (never `preview`). The ids tracked are bounded
///   (`AppConstants.codexThreadNameAskLimit`).
/// - The server is never asked to refresh the sign-in token, and nothing it sends is logged.
public actor CodexQuotaService: ProviderQuotaService {
    public typealias Apply = @Sendable (CodexQuotaOutcome) async -> Void
    private typealias Keys = CodexAppServerKeys

    private static let accountParams = Data(#"{"\#(Keys.refreshToken)":false}"#.utf8)
    private static let rateLimitsParams = Data(#"{"\#(Keys.excludeResetCreditDetails)":true}"#.utf8)

    private let locate: @Sendable () -> URL?
    private let connect: @Sendable (URL) -> CodexAppServerConnection
    private let now: @Sendable () -> Date
    private let untitledThreads: @Sendable () async -> Set<String>
    private let heldThreads: @Sendable () async -> Set<String>
    private let applyThreadNames: @Sendable ([CodexThreadName]) async -> Void
    private let apply: Apply
    /// Which untitled threads to ask now, and which are no longer asked.
    private var threadNameAsks = TitleLookupLedger(policy: .codexThreadNames)
    /// Which threads past their first lookup to ask again, and the names they last gave.
    private var nameRefresh = ThreadNameRefresh(limit: AppConstants.codexThreadNameAskLimit)

    /// Consecutive failed reads.
    public private(set) var failures = 0
    private var connection: CodexAppServerConnection?
    private var listener: Task<Void, Never>?
    /// The account read on the current connection; `nil` until read, and after `account/updated`.
    private var account: CodexAccountState?
    /// The last reading (full or merged): the base of sparse updates.
    private var snapshot: CodexRateLimitsSnapshot?
    /// The last piece of serialized work; the next one starts after it.
    private var tail: Task<Void, Never>?
    /// The read a `readNow()` joins while it is queued or running.
    private var pendingRead: Task<Void, Never>?
    /// Set by `shutDown()`: no read, outcome or server from then on.
    private var isShutDown = false

    public init(
        locate: @escaping @Sendable () -> URL? = { CodexBinaryLocator.locate() },
        connect: @escaping @Sendable (URL) -> CodexAppServerConnection = { CodexAppServerConnection(executable: $0) },
        now: @escaping @Sendable () -> Date = { Date() },
        untitledThreads: @escaping @Sendable () async -> Set<String> = { [] },
        heldThreads: @escaping @Sendable () async -> Set<String> = { [] },
        applyThreadNames: @escaping @Sendable ([CodexThreadName]) async -> Void = { _ in },
        apply: @escaping Apply
    ) {
        self.locate = locate
        self.connect = connect
        self.now = now
        self.untitledThreads = untitledThreads
        self.heldThreads = heldThreads
        self.applyThreadNames = applyThreadNames
        self.apply = apply
    }

    /// One read; returns once its outcome was applied.
    public func readNow() async {
        if let pendingRead { return await pendingRead.value }
        let read = enqueue { service in
            await service.read()
            await service.readFinished()
        }
        pendingRead = read
        await read.value
    }

    /// Closes the server (displays asleep, app quitting), after the work already queued. The next read starts a new one.
    public func suspend() async {
        await enqueue { await $0.disconnect() }.value
    }

    /// Quitting: closes the server now, without waiting for queued work (a hung request must not hold the quit), so
    /// it returns within the close sequence (stdin closed, `codexShutdownGrace`, SIGTERM and SIGKILL to the process
    /// group, `credentialReadKillGrace` after each). A read in flight then fails without being applied, and no
    /// server starts again.
    public func shutDown() async {
        isShutDown = true
        await disconnect()
    }

    // MARK: Serialized work

    private func enqueue(_ work: @escaping @Sendable (CodexQuotaService) async -> Void) -> Task<Void, Never> {
        let previous = tail
        let task = Task {
            await previous?.value
            await work(self)
        }
        tail = task
        return task
    }

    private func readFinished() {
        pendingRead = nil
    }

    private func read() async {
        guard !isShutDown else { return }
        await report(await fetch())
        await askThreadNames()
    }

    private func fetch() async -> CodexQuotaOutcome {
        do throws(CodexAppServerError) {
            guard let server = try await connected() else { return .binaryMissing }
            let subscription: CodexAccountState
            if let account, hasSubscriptionAccount {
                subscription = account
            } else {
                let result = try await call(Keys.accountReadMethod, params: Self.accountParams, on: server)
                let state = try CodexAppServerDecoder.account(from: result)
                account = state
                guard case .chatgpt = state else { return .account(state) }
                subscription = state
            }
            let result = try await call(Keys.rateLimitsReadMethod, params: Self.rateLimitsParams, on: server)
            let reading = try CodexAppServerDecoder.rateLimits(from: result)
            snapshot = reading
            // Decoded but nothing to show (other windows are not shown, one without reset is dropped): not a failure.
            guard let limits = reading.providerLimits(observedAt: now()) else { return .account(subscription) }
            return .limits(limits)
        } catch {
            // A new server at the next read: the cure for a sign-in this one no longer has (see the type's doc).
            await disconnect()
            return .failure(error)
        }
    }

    private func report(_ outcome: CodexQuotaOutcome) async {
        guard !isShutDown else { return }
        if case .failure = outcome { failures += 1 } else { failures = 0 }
        await apply(outcome)
    }

    private var hasSubscriptionAccount: Bool {
        if case .chatgpt = account { return true }
        return false
    }

    // MARK: Connection

    /// The running connection, or a new one past its handshake; `nil` when no binary is found. A connection whose
    /// server already ended (an idle exit) is dropped, not reused: reusing it would only fail the read (Ruling R5).
    private func connected() async throws(CodexAppServerError) -> CodexAppServerConnection? {
        if let connection {
            if await connection.isRunning { return connection }
            await disconnect(connection)
        }
        guard !isShutDown else { throw .processExited(ProcessRunner.launchFailureStatus) }
        guard let binary = locate() else { return nil }
        let server = connect(binary)
        do throws(CodexAppServerError) {
            try await server.start()
        } catch {
            // `start()` already ended the failed connection.
            throw Self.exchangeFailure(error)
        }
        guard !isShutDown else {
            // Shut down during the handshake: this server is not kept.
            await server.close()
            throw .processExited(ProcessRunner.launchFailureStatus)
        }
        connection = server
        account = nil
        listen(to: server)
        return server
    }

    /// The `result` of `method`. A broken exchange drops the connection; an RPC error (a proper answer) keeps it.
    private func call(
        _ method: String, params: Data, on server: CodexAppServerConnection
    ) async throws(CodexAppServerError) -> Data {
        do throws(CodexAppServerError) {
            return try await server.request(method, params: params)
        } catch {
            if case .rpc = error { throw error }
            await disconnect(server)
            throw Self.exchangeFailure(error)
        }
    }

    /// Decision on `.unsupportedFormat` from the connection: a line that broke the exchange, not this request's
    /// result, so it is transient (`.unreadableStream`), never an unsupported version.
    private static func exchangeFailure(_ error: CodexAppServerError) -> CodexAppServerError {
        if case .unsupportedFormat(let reason) = error { return .unreadableStream(reason) }
        return error
    }

    /// Closes `server` if it is still the current connection (any current one when `nil`).
    private func disconnect(_ server: CodexAppServerConnection? = nil) async {
        guard let current = connection, server.map({ $0 === current }) ?? true else { return }
        connection = nil
        account = nil
        listener?.cancel()
        listener = nil
        await current.close()
    }

    // MARK: Notifications

    private func listen(to server: CodexAppServerConnection) {
        listener = Task { [weak self] in
            for await message in server.notifications {
                guard case .notification(let method, let params) = message else { continue }
                await self?.received(method, params: params, from: server)
            }
        }
    }

    private func received(_ method: String, params: Data, from server: CodexAppServerConnection) {
        switch method {
        case Keys.rateLimitsUpdatedMethod: _ = enqueue { await $0.merge(params, from: server) }
        case Keys.accountUpdatedMethod: _ = enqueue { await $0.accountChanged(on: server) }
        case Keys.threadNameUpdatedMethod: _ = enqueue { await $0.threadRenamed(params, from: server) }
        default: break
        }
    }

    /// A sparse update over the last reading. One from an old connection, for an account without subscription
    /// quotas, without any `codex` window or that does not decode changes nothing: it is no read's result, and the
    /// next read reports the real state.
    private func merge(_ params: Data, from server: CodexAppServerConnection) async {
        guard server === connection, hasSubscriptionAccount,
              let update = try? CodexAppServerDecoder.rateLimits(from: params),
              update.primary != nil || update.secondary != nil else { return }
        let merged = snapshot?.merging(update) ?? update
        snapshot = merged
        guard let limits = merged.providerLimits(observedAt: now()) else { return }
        await report(.limits(limits))
    }

    private func accountChanged(on server: CodexAppServerConnection) async {
        guard server === connection else { return }
        account = nil
        await read()
    }

    // MARK: Thread names

    /// What one `thread/read` said about a thread's name.
    private enum ThreadNameAnswer {
        /// The thread's `name` (`nil`: null, absent or not a string).
        case name(String?)
        /// An RPC error or a result of an unknown shape: an answer that will not change.
        case final
        /// The exchange broke (timeout, exit, oversized line): the connection is dropped.
        case broken
    }

    /// Asks the live connection for the names of the threads due: first the untitled ones the ledger says are due,
    /// then the threads shown that are past their first lookup (`ThreadNameRefresh`: a rename made in Codex reaches
    /// no connection but Codex's own). A broken exchange stops the round: the threads not answered are asked on the
    /// next connection. The changed names are applied together.
    private func askThreadNames() async {
        guard !isShutDown, let server = connection, await server.isRunning else { return }
        let untitled = await untitledThreads()
        let refreshing = await heldThreads().filter { !untitled.contains($0) || threadNameAsks.isSettled($0) }
        let refreshDue = nameRefresh.due(refreshing)
        let firstDue = threadNameAsks.due(untitled, now: now())
        var names = await askFirstNames(firstDue, on: server)
        names += await refreshNames(refreshDue, on: server)
        guard !names.isEmpty, !isShutDown else { return }
        await applyThreadNames(names)
    }

    /// The first lookup of untitled threads (`TitleLookupLedger`): a name ends the asking, as a final answer does; a
    /// null name is asked again later; a broken exchange counts against the thread.
    private func askFirstNames(_ due: [String], on server: CodexAppServerConnection) async -> [CodexThreadName] {
        var names: [CodexThreadName] = []
        for threadId in due {
            guard !isShutDown, server === connection else { break }
            switch await readThreadName(threadId, on: server) {
            case .broken:
                threadNameAsks.failed(threadId, at: now())
                return names
            case .final:
                threadNameAsks.settle(threadId)
            case .name(let name?) where !name.trimmingCharacters(in: .whitespaces).isEmpty:
                threadNameAsks.settle(threadId)
                _ = nameRefresh.record(threadId, name: name)
                names.append(CodexThreadName(threadId: threadId, name: name))
            case .name:
                threadNameAsks.answeredEmpty(threadId, at: now())
            }
        }
        return names
    }

    /// Asks the threads past their first lookup again: a name that differs from the last one is returned (`nil` when
    /// the name was taken away); a final answer or a broken exchange stops asking that thread.
    private func refreshNames(_ due: [String], on server: CodexAppServerConnection) async -> [CodexThreadName] {
        var names: [CodexThreadName] = []
        for threadId in due {
            guard !isShutDown, server === connection else { break }
            switch await readThreadName(threadId, on: server) {
            case .broken:
                nameRefresh.stop(threadId)
                return names
            case .final:
                nameRefresh.stop(threadId)
            case .name(let name):
                if nameRefresh.record(threadId, name: name) {
                    names.append(CodexThreadName(threadId: threadId, name: name))
                }
            }
        }
        return names
    }

    private func readThreadName(_ threadId: String, on server: CodexAppServerConnection) async -> ThreadNameAnswer {
        let result: Data
        do throws(CodexAppServerError) {
            result = try await call(Keys.threadReadMethod, params: Self.threadReadParams(threadId), on: server)
        } catch {
            guard case .rpc = error else { return .broken }
            return .final
        }
        do throws(CodexAppServerError) {
            return .name(try CodexAppServerDecoder.threadName(from: result))
        } catch {
            // A result of an unknown shape will not change: final, as an RPC error.
            return .final
        }
    }

    private func threadRenamed(_ params: Data, from server: CodexAppServerConnection) async {
        guard server === connection, !isShutDown,
              let renamed = try? CodexAppServerDecoder.threadNameUpdate(from: params) else { return }
        threadNameAsks.settle(renamed.threadId)
        _ = nameRefresh.record(renamed.threadId, name: renamed.name)
        await applyThreadNames([renamed])
    }

    private static func threadReadParams(_ threadId: String) -> Data {
        let params: [String: Any] = [Keys.threadId: threadId, Keys.includeTurns: false]
        return (try? JSONSerialization.data(withJSONObject: params, options: .sortedKeys)) ?? Data()
    }
}
