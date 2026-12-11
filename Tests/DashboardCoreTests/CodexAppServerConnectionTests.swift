import Foundation
import Testing
@testable import DashboardCore

struct CodexAppServerConnectionTests {
    /// Starts the fake in `mode`, runs `body`, and always closes the connection, so no fake outlives its test.
    private func withServer(
        _ mode: String, requestTimeout: TimeInterval = 5, start: Bool = true,
        _ body: (CodexAppServerConnection, FakeAppServer) async throws -> Void
    ) async throws {
        let fake = try FakeAppServer(mode)
        let connection = fake.connection(requestTimeout: requestTimeout)
        defer { fake.cleanUp() }
        do {
            if start { try await connection.start() }
            try await body(connection, fake)
        } catch {
            await connection.close()
            throw error
        }
        await connection.close()
    }

    private func resultMethod(_ result: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: result) as? [String: Any])?["method"] as? String
    }

    private func firstNotification(_ connection: CodexAppServerConnection) async -> CodexAppServerMessage? {
        var iterator = connection.notifications.makeAsyncIterator()
        return await iterator.next()
    }

    /// Whether a `for await` over `notifications` ends within `seconds`; bounded, so a regression fails instead of
    /// hanging (the iteration ends at cancellation when the timer wins).
    private func notificationsEnd(_ connection: CodexAppServerConnection, within seconds: TimeInterval = 2) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in connection.notifications {}
                return !Task.isCancelled
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                return false
            }
            let ended = await group.next() ?? false
            group.cancelAll()
            return ended
        }
    }

    /// Polls `kill(-pgid, 0)` until no process of the group is left (ESRCH).
    private func groupIsGone(_ pgid: pid_t, within seconds: TimeInterval = 2) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if kill(-pgid, 0) != 0, errno == ESRCH { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func handshakeSendsInitializedOnlyAfterInitializeResponse() async throws {
        try await withServer("slowInit") { connection, fake in
            #expect(await connection.isRunning)
            let initialized = try #require(await fake.waitForLine(containing: [#"IN {"method":"initialized","params":{}}"#]))

            let lines = fake.lines
            let request = try #require(lines.firstIndex { $0.hasPrefix(#"IN {"id":1,"method":"initialize""#) })
            let response = try #require(lines.firstIndex { $0.hasPrefix(#"OUT {"id":1,"result""#) })
            let notification = try #require(lines.firstIndex(of: initialized))
            #expect(request < response)
            #expect(response < notification)
            let clientInfo = #""clientInfo":{"name":"xeneon_ai_dashboard","title":"Xeneon AI Dashboard","version":""#
            #expect(lines[request].contains(clientInfo))
        }
    }

    @Test func requestMatchesResponsesById() async throws {
        try await withServer("reverse") { connection, _ in
            async let first = connection.request("test/a", params: nil)
            async let second = connection.request("test/b", params: Data(#"{"k":1}"#.utf8))
            let (a, b) = try await (first, second)

            #expect(resultMethod(a) == "test/a")
            #expect(resultMethod(b) == "test/b")
        }
    }

    @Test func stringIdsAreEchoedVerbatim() async throws {
        let decoded = try CodexAppServerDecoder.message(from: Data(#"{"id":"42","method":"y","params":{}}"#.utf8))
        #expect(decoded == .serverRequest(id: .string("42"), method: "y", params: Data("{}".utf8)))

        try await withServer("serverRequest") { _, fake in
            #expect(await fake.waitForLine(containing: [#""id":"42""#, "-32601"]) != nil)
            #expect(await fake.waitForLine(containing: [#""id":7}"#, "-32601"]) != nil)
            #expect(!fake.lines.contains { $0.contains(#""id":42"#) || $0.contains(#""id":"7""#) })
        }
    }

    @Test func serverRequestGetsMethodNotFoundReply() async throws {
        try await withServer("serverRequest") { connection, fake in
            let reply = try #require(await fake.waitForLine(containing: ["IN {", #""id":"srv-1""#]))
            #expect(reply.contains(#""code":-32601"#))
            #expect(reply.contains(#""message":"Method not found""#))
            // Server requests are answered, never streamed: the first element is the notification sent after them.
            guard case .notification(let method, _) = await firstNotification(connection) else {
                Issue.record("no notification")
                return
            }
            #expect(method == "fake/after")
        }
    }

    @Test func notificationsAreStreamed() async throws {
        try await withServer("notify") { connection, _ in
            guard case .notification(let method, let params) = await firstNotification(connection) else {
                Issue.record("no notification")
                return
            }
            #expect(method == "account/rateLimits/updated")
            let snapshot = try CodexAppServerDecoder.rateLimits(from: params)
            #expect(snapshot.primary?.usedPercent == 12)
        }
    }

    @Test func processExitFailsPendingRequests() async throws {
        try await withServer("exitMidRequest") { connection, _ in
            await #expect(throws: CodexAppServerError.processExited(3)) {
                try await connection.request("test/a", params: nil)
            }
            #expect(await notificationsEnd(connection))
            #expect(await !connection.isRunning)
            await #expect(throws: CodexAppServerError.processExited(3)) {
                try await connection.request("test/b", params: nil)
            }
        }
    }

    @Test func requestTimesOut() async throws {
        try await withServer("silent", requestTimeout: 0.3) { connection, _ in
            let started = Date()
            await #expect(throws: CodexAppServerError.timedOut) {
                try await connection.request("test/a", params: nil)
            }
            #expect(Date().timeIntervalSince(started) < 3)
            #expect(await connection.isRunning)
        }
    }

    @Test func closeTerminatesProcessGroup() async throws {
        try await withServer("spawnChild") { connection, _ in
            guard case .notification(_, let params) = await firstNotification(connection),
                  let pid = (try JSONSerialization.jsonObject(with: params) as? [String: Any])?["pid"] as? Int else {
                Issue.record("no pid notification")
                return
            }
            let pgid = pid_t(pid)
            #expect(kill(-pgid, 0) == 0)

            await connection.close()

            #expect(await groupIsGone(pgid))
            #expect(await !connection.isRunning)
            #expect(await notificationsEnd(connection))
        }
    }

    @Test func closeFailsPendingRequests() async throws {
        try await withServer("silent") { connection, _ in
            let pending = Task { try await connection.request("test/a", params: nil) }
            try await Task.sleep(for: .milliseconds(50))
            await connection.close()

            await #expect {
                _ = try await pending.value
            } throws: { error in
                if case .processExited = error as? CodexAppServerError { return true }
                return false
            }
        }
    }

    @Test func missingExecutableFailsToLaunch() async throws {
        let connection = CodexAppServerConnection(executable: URL(fileURLWithPath: "/nonexistent/codex"))
        await #expect {
            try await connection.start()
        } throws: { error in
            if case .launchFailed = error as? CodexAppServerError { return true }
            return false
        }
        #expect(await !connection.isRunning)
        #expect(await notificationsEnd(connection))
    }

    @Test func closeBeforeStartEndsNotifications() async {
        let connection = CodexAppServerConnection(executable: URL(fileURLWithPath: "/nonexistent/codex"))

        await connection.close()

        #expect(await notificationsEnd(connection))
        #expect(await !connection.isRunning)
    }
}

struct CodexBinaryLocatorTests {
    private let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    @Test func envOverrideWins() {
        let found = CodexBinaryLocator.locate(
            environment: ["CODEX_BINARY": "/custom/codex"], home: home, isExecutable: { _ in true }
        )
        #expect(found?.path == "/custom/codex")
    }

    @Test func fallsBackToChatGPTBundle() {
        let bundled = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
        let found = CodexBinaryLocator.locate(
            environment: ["CODEX_BINARY": "/missing/codex"], home: home, isExecutable: { $0 == bundled }
        )
        #expect(found?.path == bundled)
    }

    @Test func userBinaryComesBeforeSystemPaths() {
        let found = CodexBinaryLocator.locate(environment: [:], home: home, isExecutable: { _ in true })
        #expect(found?.path == "/Users/example/.local/bin/codex")
    }

    @Test func nothingFoundIsNil() {
        #expect(CodexBinaryLocator.locate(environment: [:], home: home, isExecutable: { _ in false }) == nil)
    }
}

/// The version sent with `initialize` is the repository's `VERSION`: a release bump must not leave it behind.
@Test func clientVersionMatchesTheVersionFile() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let version = try String(contentsOf: root.appendingPathComponent("VERSION"), encoding: .utf8)
    #expect(CodexAppServerKeys.clientVersion == version.trimmingCharacters(in: .whitespacesAndNewlines))
}
