import Foundation
import Testing
@testable import DashboardCore

struct ProcessRunnerTests {
    private let shell = URL(fileURLWithPath: "/bin/sh")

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

    @Test func timeoutKillsAndReports() async {
        let started = Date()
        let result = await ProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["5"], timeout: 0.2, outputLimit: 1024
        )

        #expect(result.timedOut)
        #expect(Date().timeIntervalSince(started) < 2)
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
