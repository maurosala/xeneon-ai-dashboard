import Foundation
import Testing
@testable import DashboardCore

/// The guarded commands we write into settings.json / hooks.json, run for real through `/bin/sh -c` as Claude Code
/// and Codex do: a no-op when the binary is gone (`brew uninstall` without `teardown`), a transparent `exec` otherwise.
final class DashboardCommandLineTests {
    private struct ShellRun {
        let status: Int32
        let stdout: Data
        let stderr: Data
    }

    private let root: URL
    /// A path with a space and a single quote, the worst case for the quoting.
    private let stubBinary: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("guard-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("it's an app/bin", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        stubBinary = folder.appendingPathComponent("edge-dashboard-hook")
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// A stand-in binary: echoes its arguments and stdin to stdout, writes a line to stderr, exits 7.
    private func writeStub() throws {
        let script = """
        #!/bin/sh
        printf '<%s>' "$@"
        cat
        printf 'stub stderr' >&2
        exit 7
        """
        try Data(script.utf8).write(to: stubBinary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubBinary.path)
    }

    private func shell(_ command: String, stdin: Data) throws -> ShellRun {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.currentDirectoryURL = root
        let input = Pipe(), output = Pipe(), errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: stdin)
        try input.fileHandleForWriting.close()
        let stdout = try output.fileHandleForReading.readToEnd() ?? Data()
        let stderr = try errors.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return ShellRun(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    /// Every kind of command we write, with the arguments the binary must receive.
    private func commands(hookBinary: String) -> [(command: String, arguments: [String])] {
        [
            (ClaudeSettingsPatcher.hookCommand(hookBinary: hookBinary, event: .stop), ["hook", "Stop"]),
            (ClaudeSettingsPatcher.statusLineCommand(hookBinary: hookBinary), ["statusline"]),
            (CodexHooksPatcher.hookCommand(hookBinary: hookBinary, event: .subagentStop), ["hook", "codex", "SubagentStop"]),
        ]
    }

    @Test func missingBinaryIsASilentSuccess() throws {
        for (command, _) in commands(hookBinary: stubBinary.path) {
            let result = try shell(command, stdin: Data(#"{"session_id":"s"}"#.utf8))
            #expect(result.status == 0, "\(command)")
            #expect(result.stdout.isEmpty, "\(command)")
            #expect(result.stderr.isEmpty, "\(command): \(String(decoding: result.stderr, as: UTF8.self))")
        }
    }

    @Test func presentBinaryGetsArgumentsStdinAndExitStatusUnchanged() throws {
        try writeStub()
        let stdin = Data("{\"rate_limits\":{}}\nsecond line with 'quotes' and $HOME\n".utf8)
        for (command, arguments) in commands(hookBinary: stubBinary.path) {
            let result = try shell(command, stdin: stdin)
            let echoedArguments = arguments.map { "<\($0)>" }.joined()
            #expect(result.status == 7, "\(command)")
            #expect(result.stdout == Data(echoedArguments.utf8) + stdin, "\(command)")
            #expect(result.stderr == Data("stub stderr".utf8), "\(command)")
        }
    }

    @Test func commandsAreGuardedExecs() {
        let command = ClaudeSettingsPatcher.hookCommand(hookBinary: "/opt/edge/edge-dashboard-hook", event: .stop)
        #expect(command == "[ -x '/opt/edge/edge-dashboard-hook' ] || exit 0; exec '/opt/edge/edge-dashboard-hook' hook Stop")
    }
}
