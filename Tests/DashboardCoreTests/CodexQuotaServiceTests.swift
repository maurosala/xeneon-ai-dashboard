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

    init(_ mode: String, binary: URL? = URL(fileURLWithPath: "/fake/codex")) throws {
        let fake = try FakeAppServer(mode)
        self.fake = fake
        let outcomes = outcomes
        let connections = connections
        service = CodexQuotaService(
            locate: { binary },
            connect: { _ in
                let connection = fake.connection()
                connections.append(connection)
                return connection
            },
            now: { Self.now },
            apply: { outcome in outcomes.append(outcome) }
        )
    }

    var applied: [CodexQuotaOutcome] { outcomes.all }
    var opened: [CodexAppServerConnection] { connections.all }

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
        _ mode: String, binary: URL? = URL(fileURLWithPath: "/fake/codex"),
        _ body: (ServiceHarness) async throws -> Void
    ) async throws {
        let harness = try ServiceHarness(mode, binary: binary)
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

    @Test func accountUpdatedReReadsTheAccount() async throws {
        try await withHarness("signIn") { harness in
            await harness.service.readNow()

            let applied = await harness.waitForOutcomes(2)
            #expect(applied == [.account(.signedOut), .limits(fixtureLimits)])
            #expect(harness.receivedMethods.filter { $0 == "account/read" }.count == 2)
            #expect(harness.opened.count == 1)
        }
    }

    @Test func serverExitKeepsLastReadingAndRestartsWithBackoff() async throws {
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
