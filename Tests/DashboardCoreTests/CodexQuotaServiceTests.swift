import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Items appended from any task, read back in order.
private final class Recorder<Element: Sendable>: Sendable {
    private let items = Mutex<[Element]>([])

    func append(_ item: Element) { items.withLock { $0.append(item) } }
    var all: [Element] { items.withLock { $0 } }
}

/// A `CodexQuotaService` over `fake-app-server.sh`: records every applied outcome and every connection it made.
/// The binary lookup is injected, so no real `codex` is ever found or launched.
private final class ServiceHarness: Sendable {
    static let now = Date(timeIntervalSince1970: 1_796_780_000)

    let fake: FakeAppServer
    let service: CodexQuotaService
    private let outcomes = Recorder<CodexQuotaOutcome>()
    private let connections = Recorder<CodexAppServerConnection>()
    private let threadNames = Recorder<[CodexThreadName]>()

    /// `untitled`: the Codex session ids the dashboard has no name for; `held`: all the Codex session ids it shows
    /// (what the app hands the service).
    init(
        _ mode: String, binary: URL? = URL(fileURLWithPath: "/fake/codex"), untitled: Set<String> = [],
        held: Set<String> = []
    ) throws {
        let fake = try FakeAppServer(mode)
        self.fake = fake
        let outcomes = outcomes
        let connections = connections
        let threadNames = threadNames
        service = CodexQuotaService(
            locate: { binary },
            connect: { _ in
                let connection = fake.connection()
                connections.append(connection)
                return connection
            },
            now: { Self.now },
            untitledThreads: { untitled },
            heldThreads: { held },
            applyThreadNames: { names in threadNames.append(names) },
            apply: { outcome in outcomes.append(outcome) }
        )
    }

    var applied: [CodexQuotaOutcome] { outcomes.all }
    var appliedThreadNames: [CodexThreadName] { threadNames.all.flatMap { $0 } }

    /// Polls until `count` thread names were applied; bounded so a missing one fails instead of hanging.
    func waitForThreadNames(_ count: Int, within seconds: TimeInterval = 5) async -> [CodexThreadName] {
        let deadline = Date().addingTimeInterval(seconds)
        while appliedThreadNames.count < count, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return appliedThreadNames
    }
    var opened: [CodexAppServerConnection] { connections.all }

    /// The `thread/read` requests the fake received, in order.
    var threadReads: [String] {
        fake.lines.filter { $0.hasPrefix("IN ") && $0.contains(#""method":"thread/read""#) }
    }

    func threadReads(of threadId: String) -> Int {
        threadReads.filter { $0.contains(#""threadId":"\#(threadId)""#) }.count
    }

    /// The methods the fake received, in order.
    var receivedMethods: [String] {
        fake.lines.filter { $0.hasPrefix("IN ") }.compactMap { line in
            let json = Data(line.dropFirst(3).utf8)
            return (try? JSONSerialization.jsonObject(with: json) as? [String: Any])?["method"] as? String
        }
    }

    /// Polls until `count` outcomes were applied; bounded so a missing one fails instead of hanging.
    func waitForOutcomes(_ count: Int, within seconds: TimeInterval = 5) async -> [CodexQuotaOutcome] {
        let deadline = Date().addingTimeInterval(seconds)
        while applied.count < count, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return applied
    }

    /// Closes every connection, so no fake outlives its test.
    func tearDown() async {
        await service.suspend()
        for connection in opened { await connection.close() }
        fake.cleanUp()
    }
}

private func limits(fiveHourUsed: Double, weeklyUsed: Double) -> ProviderLimits {
    ProviderLimits(
        provider: .codex,
        fiveHour: LimitWindow(
            usedPercent: fiveHourUsed, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_796_785_065)
        ),
        weekly: LimitWindow(usedPercent: weeklyUsed, windowMinutes: 10080, resetsAt: Date(timeIntervalSince1970: 1_796_981_097)),
        observedAt: ServiceHarness.now,
        source: .codexAppServer
    )
}

struct CodexQuotaServiceTests {
    private let fixtureLimits = limits(fiveHourUsed: 0, weeklyUsed: 17)

    private func withHarness(
        _ mode: String, binary: URL? = URL(fileURLWithPath: "/fake/codex"), untitled: Set<String> = [],
        held: Set<String> = [], _ body: (ServiceHarness) async throws -> Void
    ) async throws {
        let harness = try ServiceHarness(mode, binary: binary, untitled: untitled, held: held)
        do {
            try await body(harness)
        } catch {
            await harness.tearDown()
            throw error
        }
        await harness.tearDown()
    }

    @Test func okReadAppliesCodexAppServerLimits() async throws {
        try await withHarness("ok") { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.limits(fixtureLimits)])
            #expect(harness.applied.first?.integrationStatus == .ready)
            #expect(await harness.service.failures == 0)
        }
    }

    @Test func signedOutAccountReportsLoginRequiredWithoutReading() async throws {
        try await withHarness("signedOut") { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.account(.signedOut)])
            #expect(harness.applied.first?.integrationStatus == .loginRequired)
            #expect(!harness.receivedMethods.contains("account/rateLimits/read"))
        }
    }

    @Test func apiKeyAccountReportsQuotaNotApplicable() async throws {
        try await withHarness("apiKey") { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.account(.apiKey)])
            #expect(harness.applied.first?.integrationStatus == .quotaNotApplicable)
            #expect(await harness.service.failures == 0)
        }
    }

    @Test func binaryMissingReportsNotInstalled() async throws {
        try await withHarness("ok", binary: nil) { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.binaryMissing])
            #expect(harness.applied.first?.integrationStatus == .notInstalled)
            #expect(harness.opened.isEmpty)
            #expect(await harness.service.failures == 0)
        }
    }

    @Test func badEnvelopeReportsUnsupportedVersion() async throws {
        try await withHarness("badEnvelope") { harness in
            await harness.service.readNow()

            let outcome = try #require(harness.applied.first)
            #expect(harness.applied.count == 1)
            #expect(outcome.integrationStatus == .unsupportedVersion)
            #expect(await harness.service.failures == 1)

            // A failed read is never retried on the same server (it may hold a stale sign-in).
            await harness.service.readNow()
            #expect(harness.opened.count == 2)
            #expect(await harness.service.failures == 2)
        }
    }

    /// Decision 1: an unreadable line fails the pending request with `.unsupportedFormat` at the connection level;
    /// that is a broken exchange, not an unsupported result shape.
    @Test func unreadableLineIsATransientErrorAndRestartsTheConnection() async throws {
        try await withHarness("garbage") { harness in
            await harness.service.readNow()

            let outcome = try #require(harness.applied.first)
            guard case .failure(.unreadableStream) = outcome else {
                Issue.record("expected an unreadable stream, got \(outcome)")
                return
            }
            guard case .transientError = outcome.integrationStatus else {
                Issue.record("expected a transient error, got \(outcome.integrationStatus)")
                return
            }
            await harness.service.readNow()
            #expect(harness.opened.count == 2)
        }
    }

    @Test func sparseUpdateNotificationMergesAndApplies() async throws {
        try await withHarness("sparseUpdate") { harness in
            await harness.service.readNow()

            let applied = await harness.waitForOutcomes(2)
            #expect(applied == [.limits(fixtureLimits), .limits(limits(fiveHourUsed: 4, weeklyUsed: 17))])
        }
    }

    /// An `account/rateLimits/updated` of another bucket changes nothing: the next (Codex) update merges into the
    /// read snapshot as if the foreign one never came.
    @Test func foreignBucketUpdateDoesNotChangeTheReading() async throws {
        try await withHarness("foreignUpdate") { harness in
            await harness.service.readNow()

            let applied = await harness.waitForOutcomes(2)
            #expect(applied == [.limits(fixtureLimits), .limits(limits(fiveHourUsed: 4, weeklyUsed: 17))])
        }
    }

    /// A read whose only bucket belongs to another limit has nothing to show for Codex: ready, no failure.
    @Test func foreignBucketReadIsReadyWithoutReading() async throws {
        try await withHarness("foreignRead") { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.account(.chatgpt(plan: "team"))])
            #expect(harness.applied.first?.integrationStatus == .ready)
            #expect(await harness.service.failures == 0)
        }
    }

    @Test func accountUpdatedReReadsTheAccount() async throws {
        try await withHarness("signIn") { harness in
            await harness.service.readNow()

            let applied = await harness.waitForOutcomes(2)
            #expect(applied == [.account(.signedOut), .limits(fixtureLimits)])
            #expect(harness.receivedMethods.filter { $0 == "account/read" }.count == 2)
            #expect(harness.opened.count == 1)
        }
    }

    /// Ruling R5: a server that exited while idle is not reused. The next read starts a new one and succeeds: no
    /// failed read, no "dati datati" blip, no backoff step.
    /// A rate-limits read answered with an RPC error fails, and the next read starts a new server: a server keeps the
    /// sign-in it started with, so after a new `codex login` only a new one reads the valid token (seen live: 401
    /// "invalidated oauth token" from the old server for as long as it ran).
    @Test func rpcErrorOnAQuotaReadRestartsTheServer() async throws {
        try await withHarness("rpcError") { harness in
            await harness.service.readNow()
            let outcome = try #require(harness.applied.first)
            guard case .failure(.rpc) = outcome else {
                Issue.record("expected an RPC error, got \(outcome)")
                return
            }
            #expect(await harness.service.failures == 1)

            await harness.service.readNow()
            #expect(harness.opened.count == 2)
            #expect(harness.receivedMethods.filter { $0 == "initialize" }.count == 2)
            #expect(await harness.service.failures == 2)
        }
    }

    @Test func idleServerExitStartsANewServerAtTheNextRead() async throws {
        try await withHarness("exitWhenIdle") { harness in
            await harness.service.readNow()
            #expect(harness.applied == [.limits(fixtureLimits)])
            let first = try #require(harness.opened.first)
            let deadline = Date().addingTimeInterval(5)
            while await first.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
            #expect(await !first.isRunning)

            await harness.service.readNow()
            #expect(harness.opened.count == 2)
            #expect(harness.receivedMethods.filter { $0 == "initialize" }.count == 2)
            #expect(harness.applied == [.limits(fixtureLimits), .limits(fixtureLimits)])
            #expect(await harness.service.failures == 0)
        }
    }

    /// A server that exits during a request: that read fails (the last reading stays), the backoff grows, and the
    /// next read starts a new server.
    @Test func serverExitMidRequestFailsAndRestarts() async throws {
        try await withHarness("exitAfterInit") { harness in
            await harness.service.readNow()
            #expect(harness.applied == [.limits(fixtureLimits)])

            await harness.service.readNow()
            #expect(harness.applied.count == 2)
            #expect(harness.applied.last == .failure(.processExited(3)))
            #expect(harness.applied.last?.integrationStatus == .transientError(CodexAppServerError.processExited(3).description))
            #expect(await harness.service.failures == 1)

            await harness.service.readNow()
            #expect(harness.opened.count == 2)
            #expect(harness.receivedMethods.filter { $0 == "initialize" }.count == 2)
            #expect(harness.applied == [.limits(fixtureLimits), .failure(.processExited(3)), .limits(fixtureLimits)])
            #expect(await harness.service.failures == 0)
        }
    }

    /// A server that fails on start is a failure each time: the backoff grows, and each read tries a new server.
    @Test func serverFailingOnStartFailsAndBacksOff() async throws {
        try await withHarness("exitOnInit") { harness in
            await harness.service.readNow()
            #expect(harness.applied == [.failure(.processExited(3))])
            #expect(await harness.service.failures == 1)

            await harness.service.readNow()
            #expect(harness.applied == [.failure(.processExited(3)), .failure(.processExited(3))])
            #expect(await harness.service.failures == 2)
            #expect(harness.opened.count == 2)
        }
    }

    /// No turn method ever; no thread method while the dashboard wants no thread name.
    @Test func neverSendsTurnOrThreadMethods() async throws {
        try await withHarness("sparseUpdate") { harness in
            await harness.service.readNow()
            _ = await harness.waitForOutcomes(2)
            await harness.service.readNow()

            let allowed: Set = ["initialize", "initialized", "account/read", "account/rateLimits/read"]
            #expect(Set(harness.receivedMethods).isSubset(of: allowed))
            let lines = harness.fake.lines
            let accountRead = lines.filter { $0.contains(#""method":"account/read""#) }
            #expect(!accountRead.isEmpty)
            #expect(accountRead.allSatisfy { $0.contains(#""params":{"refreshToken":false}"#) })
            let limitsRead = lines.filter { $0.contains(#""method":"account/rateLimits/read""#) }
            #expect(limitsRead.count == 2)
            #expect(limitsRead.allSatisfy { $0.contains(#""params":{"excludeResetCreditDetails":true}"#) })
        }
    }

    // MARK: Thread names (L2)

    /// After a quota read, on the live connection, each untitled session is asked with `thread/read`
    /// (`includeTurns: false`): a name is applied and an RPC error falls back, and neither is asked again; a null name
    /// falls back and is asked again at the next read (I1). Only `name` is read: never `preview`.
    @Test func untitledThreadsAreAskedAfterAQuotaRead() async throws {
        try await withHarness("threads", untitled: ["named", "unnamed", "missing"]) { harness in
            await harness.service.readNow()
            // The fake also renames two other threads by notification (`threadNameUpdatedNotificationIsApplied`).
            let asked: Set = ["named", "unnamed", "missing"]
            let names = await harness.waitForThreadNames(3).filter { asked.contains($0.threadId) }
            #expect(names == [CodexThreadName(threadId: "named", name: "Elenca i file in Downloads")])
            await harness.service.readNow()

            #expect(harness.threadReads(of: "named") == 1)
            #expect(harness.threadReads(of: "missing") == 1)
            #expect(harness.threadReads(of: "unnamed") == 2)
            #expect(harness.threadReads.allSatisfy { $0.contains(#""params":{"includeTurns":false,"threadId":""#) })
            #expect(harness.receivedMethods.filter { $0 == "account/rateLimits/read" }.count == 2)
            #expect(harness.opened.count == 1)
            #expect(!harness.appliedThreadNames.contains { $0.name?.contains("SECRET") == true })
            #expect(harness.applied == [.limits(fixtureLimits), .limits(fixtureLimits)])
        }
    }

    /// I1: a thread that keeps answering a null name is asked at most `codexThreadNameMaxEmptyAnswers` times.
    @Test func nullThreadNameIsAskedUpToTheCap() async throws {
        try await withHarness("threads", untitled: ["unnamed"]) { harness in
            for _ in 0..<(AppConstants.codexThreadNameMaxEmptyAnswers + 2) { await harness.service.readNow() }
            #expect(harness.threadReads(of: "unnamed") == AppConstants.codexThreadNameMaxEmptyAnswers)
            #expect(harness.opened.count == 1)
        }
    }

    /// M1: a `thread/read` that breaks the exchange (here the server exits) drops the connection, as for a read; after
    /// `codexThreadNameMaxFailures` such failures the thread is no longer asked, and the quota reads go on.
    @Test func brokenThreadReadsStopAfterTheFailureCap() async throws {
        try await withHarness("threadsExit", untitled: ["crash"]) { harness in
            for _ in 0..<4 { await harness.service.readNow() }
            #expect(harness.threadReads(of: "crash") == AppConstants.codexThreadNameMaxFailures)
            #expect(harness.opened.count == AppConstants.codexThreadNameMaxFailures + 1)
            #expect(harness.applied == Array(repeating: .limits(fixtureLimits), count: 4))
        }
    }

    /// A rename made in Codex goes through its own server, so no `thread/name/updated` reaches this connection: a
    /// named thread is asked again at every read, and a different name is applied (the same one is not).
    @Test func namedThreadsAreAskedAgainSoARenameShows() async throws {
        try await withHarness("threads", untitled: ["renamed"], held: ["renamed"]) { harness in
            for _ in 0..<3 { await harness.service.readNow() }
            let names = harness.appliedThreadNames.filter { $0.threadId == "renamed" }
            #expect(names == [CodexThreadName(threadId: "renamed", name: "Proquot"),
                              CodexThreadName(threadId: "renamed", name: "Proqot")])
            #expect(harness.threadReads(of: "renamed") == 3)
            #expect(harness.opened.count == 1)
        }
    }

    /// A named thread whose `thread/read` breaks the exchange is no longer asked again; the quota reads go on.
    @Test func aBrokenRefreshStopsAskingThatThread() async throws {
        try await withHarness("threadsExit", held: ["crash"]) { harness in
            for _ in 0..<3 { await harness.service.readNow() }
            #expect(harness.threadReads(of: "crash") == 1)
            #expect(harness.applied == Array(repeating: .limits(fixtureLimits), count: 3))
        }
    }

    /// `thread/name/updated` names (or un-names) a thread at once.
    @Test func threadNameUpdatedNotificationIsApplied() async throws {
        try await withHarness("threads") { harness in
            await harness.service.readNow()
            let names = await harness.waitForThreadNames(2)
            #expect(names == [CodexThreadName(threadId: "other", name: "Rinominata"), CodexThreadName(threadId: "cleared", name: nil)])
            #expect(!harness.receivedMethods.contains("thread/read"))
        }
    }

    /// Never a server started for titles: without a binary (no connection) nothing is asked.
    @Test func noConnectionAsksNoThreadName() async throws {
        try await withHarness("threads", binary: nil, untitled: ["named"]) { harness in
            await harness.service.readNow()
            #expect(harness.applied == [.binaryMissing])
            #expect(harness.opened.isEmpty)
            #expect(harness.appliedThreadNames.isEmpty)
        }
    }

    /// Decision 2: a read that arrives while one runs joins it: one connection, no overlapping requests.
    @Test func concurrentReadsShareOneConnectionAndOneRequest() async throws {
        try await withHarness("ok") { harness in
            async let first: Void = harness.service.readNow()
            async let second: Void = harness.service.readNow()
            _ = await (first, second)

            #expect(harness.opened.count == 1)
            #expect(harness.receivedMethods.filter { $0 == "account/rateLimits/read" }.count == 1)
            #expect(harness.applied == [.limits(fixtureLimits)])
        }
    }

    /// A result that decodes with no window to show (both null) is no failure: ready, nothing stored, no backoff.
    @Test func nullWindowsAreReadyWithoutReading() async throws {
        try await withHarness("nullWindows") { harness in
            await harness.service.readNow()

            #expect(harness.applied == [.account(.chatgpt(plan: "team"))])
            #expect(harness.applied.first?.integrationStatus == .ready)
            #expect(await harness.service.failures == 0)
        }
    }

    /// Other durations are not shown and a window without reset is dropped: the last reading stays (it ages under the
    /// stale rules), the status is ready and the backoff does not grow.
    @Test func undisplayableWindowsKeepTheLastReadingWithoutFailure() async throws {
        try await withHarness("otherWindows") { harness in
            await harness.service.readNow()
            await harness.service.readNow()

            #expect(harness.applied == [.limits(fixtureLimits), .account(.chatgpt(plan: "team"))])
            #expect(harness.applied.allSatisfy { $0.integrationStatus == .ready })
            #expect(await harness.service.failures == 0)
        }
    }

    /// Quitting must not wait behind a hung request: `shutDown()` closes at once, the read in flight applies nothing.
    @Test func shutDownDuringAHungReadClosesAtOnce() async throws {
        try await withHarness("silent") { harness in
            let read = Task { await harness.service.readNow() }
            #expect(await harness.fake.waitForLine(containing: [#""method":"account/read""#]) != nil)
            let connection = try #require(harness.opened.first)

            let started = Date()
            await harness.service.shutDown()

            #expect(Date().timeIntervalSince(started) < 2)
            #expect(await !connection.isRunning)
            await read.value
            #expect(harness.applied.isEmpty)
            await harness.service.readNow()
            #expect(harness.opened.count == 1)
        }
    }

    /// The quit path runs the whole close sequence: the server's process group (a grandchild included) is gone.
    @Test func shutDownTerminatesTheServerProcessGroup() async throws {
        try await withHarness("spawnChild") { harness in
            await harness.service.readNow()
            let line = try #require(await harness.fake.waitForLine(containing: [#"OUT {"method":"fake/pid""#]))
            let pid = try #require(line.split(separator: ":").last.flatMap { Int32($0.filter(\.isNumber)) })
            #expect(kill(-pid, 0) == 0)

            await harness.service.shutDown()

            // Signals are delivered asynchronously: poll, bounded, until no process of the group is left.
            let deadline = Date().addingTimeInterval(2)
            var isGone = false
            while !isGone, Date() < deadline {
                isGone = kill(-pid, 0) != 0 && errno == ESRCH
                if !isGone { try await Task.sleep(for: .milliseconds(20)) }
            }
            #expect(isGone)
        }
    }

    @Test func suspendClosesTheProcess() async throws {
        try await withHarness("ok") { harness in
            await harness.service.readNow()
            let connection = try #require(harness.opened.first)
            #expect(await connection.isRunning)

            await harness.service.suspend()

            #expect(await !connection.isRunning)
            #expect(await harness.fake.waitForLine(containing: ["END"]) != nil)
            await harness.service.readNow()
            #expect(harness.opened.count == 2)
        }
    }
}
