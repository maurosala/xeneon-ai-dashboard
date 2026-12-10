import Foundation
import Testing
@testable import DashboardCore

struct ProcessRunnerTests {
    private let shell = URL(fileURLWithPath: "/bin/sh")

    private func printedPid(_ result: ProcessResult) -> pid_t? {
        pid_t(String(decoding: result.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Polls `kill(pid, 0)` until it fails with ESRCH (an orphan is reaped by launchd shortly after it dies).
    private func isGone(_ pid: pid_t, within seconds: TimeInterval = 2) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if kill(pid, 0) != 0, errno == ESRCH { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func cancellingTheTaskStopsTheProcessGroupPromptly() async throws {
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("cancel-\(UUID().uuidString).pid")
        defer { try? FileManager.default.removeItem(at: pidFile) }
        let run = Task {
            await ProcessRunner.run(
                executable: shell, arguments: ["-c", "echo $$ > '\(pidFile.path)'; sleep 60 & wait"], timeout: 60,
                outputLimit: 1024
            )
        }
        var pid: pid_t?
        for _ in 0..<500 where pid == nil {
            pid = (try? String(contentsOf: pidFile, encoding: .utf8)).flatMap {
                pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            if pid == nil { try await Task.sleep(for: .milliseconds(10)) }
        }
        let started = Date()
        run.cancel()
        let result = await run.value

        #expect(Date().timeIntervalSince(started) < 5)
        #expect(result.timedOut)
        let leader = try #require(pid)
        #expect(await isGone(leader))
    }

    @Test func capturesStdoutAndStderrSeparately() async {
        let result = await ProcessRunner.run(
            executable: shell, arguments: ["-c", "printf out; printf err >&2; exit 3"], timeout: 5, outputLimit: 1024
        )

        #expect(result.status == 3)
        #expect(String(decoding: result.stdout, as: UTF8.self) == "out")
        #expect(String(decoding: result.stderr, as: UTF8.self) == "err")
        #expect(!result.timedOut)
        #expect(!result.truncated)
    }

    @Test func argumentsAreNotInterpretedByAShell() async {
        let result = await ProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["$HOME", ";", "*"], timeout: 5, outputLimit: 1024
        )

        #expect(String(decoding: result.stdout, as: UTF8.self) == "$HOME ; *\n")
    }

    @Test func timeoutKillsAndReports() async throws {
        let started = Date()
        // `exec` keeps the pid printed by the shell: it becomes the sleep itself.
        let result = await ProcessRunner.run(
            executable: shell, arguments: ["-c", "echo $$; exec /bin/sleep 5"], timeout: 0.2, outputLimit: 1024
        )

        #expect(result.timedOut)
        #expect(Date().timeIntervalSince(started) < 2)
        let pid = try #require(printedPid(result))
        #expect(await isGone(pid))
    }

    /// The shell and its background sleep ignore SIGTERM (an ignored signal is inherited), so only a SIGKILL sent to
    /// the whole group ends the grandchild, which would otherwise keep the pipes open.
    @Test func timeoutKillsTheWholeProcessGroup() async throws {
        let script = "trap '' TERM; /bin/sleep 30 & echo $!; wait"
        let started = Date()
        let result = await ProcessRunner.run(
            executable: shell, arguments: ["-c", script], timeout: 0.2, outputLimit: 1024
        )

        #expect(result.timedOut)
        #expect(Date().timeIntervalSince(started) < 2)
        let grandchild = try #require(printedPid(result))
        #expect(await isGone(grandchild))
    }

    @Test func outputLimitTruncates() async {
        let result = await ProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["0123456789"], timeout: 5, outputLimit: 4
        )

        #expect(result.stdout == Data("0123".utf8))
        #expect(result.truncated)
        #expect(result.status == 0)
        #expect(!result.timedOut)
    }

    @Test func largeOutputOnBothPipesDoesNotDeadlock() async {
        let script = "head -c 300000 /dev/zero; head -c 300000 /dev/zero >&2"
        let result = await ProcessRunner.run(executable: shell, arguments: ["-c", script], timeout: 5, outputLimit: 1 << 20)

        #expect(!result.timedOut)
        #expect(result.stdout.count == 300_000)
        #expect(result.stderr.count == 300_000)
    }

    @Test func missingExecutableFailsWithoutThrowing() async {
        let result = await ProcessRunner.run(
            executable: URL(fileURLWithPath: "/nonexistent/claude"), arguments: [], timeout: 1, outputLimit: 1024
        )

        #expect(result.status == ProcessRunner.launchFailureStatus)
        #expect(!result.stderr.isEmpty)
        #expect(!result.timedOut)
    }
}

struct ClaudeBinaryLocatorTests {
    private let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)

    @Test func environmentOverrideWinsWhenExecutable() {
        let found = ClaudeBinaryLocator.locate(
            environment: ["CLAUDE_BINARY": "/custom/claude"], home: home, isExecutable: { _ in true }
        )
        #expect(found?.path == "/custom/claude")
    }

    @Test func fallsBackInOrder() {
        let executable: Set<String> = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        let found = ClaudeBinaryLocator.locate(
            environment: ["CLAUDE_BINARY": "/missing/claude"], home: home, isExecutable: { executable.contains($0) }
        )
        #expect(found?.path == "/opt/homebrew/bin/claude")

        let local = ClaudeBinaryLocator.locate(
            environment: [:], home: home, isExecutable: { $0 == "/Users/example/.local/bin/claude" || executable.contains($0) }
        )
        #expect(local?.path == "/Users/example/.local/bin/claude")
    }

    @Test func nothingFoundIsNil() {
        #expect(ClaudeBinaryLocator.locate(environment: [:], home: home, isExecutable: { _ in false }) == nil)
    }
}
