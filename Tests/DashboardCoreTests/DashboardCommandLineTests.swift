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
        stubBinary = folder.appendingPathComponent("xeneon-ai-dashboard-hook")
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

    /// Every Antigravity hook command, with its arguments and the body the relay prints for that event.
    private func antigravityCommands(hookBinary: String) -> [(command: String, arguments: [String], body: Data)] {
        AntigravityHookEvent.allCases.map { event in
            (AntigravityHooksPatcher.hookCommand(hookBinary: hookBinary, event: event),
             ["hook", "antigravity", event.rawValue],
             HookInvocation(provider: .antigravity, event: event.rawValue).responseBody)
        }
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

    /// Ruling F-1: once the binary is gone, the Antigravity command itself prints what the relay would have printed.
    @Test func missingBinaryAntigravityCommandPrintsTheRelayBody() throws {
        for (command, _, body) in antigravityCommands(hookBinary: stubBinary.path) {
            let result = try shell(command, stdin: Data(#"{"conversationId":"c"}"#.utf8))
            #expect(result.status == 0, "\(command)")
            #expect(result.stdout == body, "\(command): \(String(decoding: result.stdout, as: UTF8.self))")
            #expect(result.stderr.isEmpty, "\(command): \(String(decoding: result.stderr, as: UTF8.self))")
        }
    }

    @Test func presentBinaryAntigravityCommandIsATransparentExec() throws {
        try writeStub()
        let stdin = Data("{\"conversationId\":\"c\"}\nsecond line with 'quotes' and $HOME\n".utf8)
        for (command, arguments, _) in antigravityCommands(hookBinary: stubBinary.path) {
            let result = try shell(command, stdin: stdin)
            let echoedArguments = arguments.map { "<\($0)>" }.joined()
            #expect(result.status == 7, "\(command)")
            #expect(result.stdout == Data(echoedArguments.utf8) + stdin, "\(command)")
            #expect(result.stderr == Data("stub stderr".utf8), "\(command)")
        }
    }

    /// The bodies are single-quoted into the command: they must never need escaping.
    @Test func antigravityBodiesNeedNoQuoting() {
        for event in AntigravityHookEvent.allCases {
            #expect(!event.responseLine.contains("'"), "\(event)")
            #expect(!event.responseLine.contains("\n"), "\(event)")
        }
    }

    @Test func antigravityCommandsPrintTheirBodyWhenTheBinaryIsMissing() {
        let bin = "/opt/edge/xeneon-ai-dashboard-hook"
        #expect(AntigravityHooksPatcher.hookCommand(hookBinary: bin, event: .preToolUse)
            == #"[ -x '/opt/edge/xeneon-ai-dashboard-hook' ] || { printf '%s\n' '{"decision":"allow"}'; exit 0; }; exec '/opt/edge/xeneon-ai-dashboard-hook' hook antigravity PreToolUse"#)
        #expect(AntigravityHooksPatcher.hookCommand(hookBinary: bin, event: .stop)
            == #"[ -x '/opt/edge/xeneon-ai-dashboard-hook' ] || { printf '%s\n' '{}'; exit 0; }; exec '/opt/edge/xeneon-ai-dashboard-hook' hook antigravity Stop"#)
    }

    @Test func everyWrittenFormIsRecognisedAndForeignOnesAreNot() {
        let bin = stubBinary.path
        for (command, _) in commands(hookBinary: bin) { #expect(DashboardCommandLine.isDashboardCommand(command), "\(command)") }
        for (command, _, _) in antigravityCommands(hookBinary: bin) {
            #expect(DashboardCommandLine.isDashboardCommand(command), "\(command)")
        }
        let quoted = ShellSyntax.quoted(bin)
        let other = ShellSyntax.quoted("/opt/other/xeneon-ai-dashboard-hook")
        let foreign = [
            // a fallback that runs something else, or prints a body we never write
            "[ -x \(quoted) ] || { rm -rf ~; exit 0; }; exec \(quoted) hook antigravity Stop",
            "[ -x \(quoted) ] || { printf '%s\\n' '{\"decision\":\"deny\"}'; exit 0; }; exec \(quoted) hook antigravity PreToolUse",
            // the guard tests one binary and runs another
            "[ -x \(quoted) ] || { printf '%s\\n' '{}'; exit 0; }; exec \(other) hook antigravity Stop",
            // our guard around a foreign binary
            "[ -x '/usr/bin/true' ] || { printf '%s\\n' '{}'; exit 0; }; exec '/usr/bin/true' hook antigravity Stop",
            "[ -x \(quoted) ] || { printf '%s\\n' '{}'; exit 0; }; exec \(quoted) install",
        ]
        for command in foreign { #expect(!DashboardCommandLine.isDashboardCommand(command), "\(command)") }
    }

    @Test func commandsAreGuardedExecs() {
        let command = ClaudeSettingsPatcher.hookCommand(hookBinary: "/opt/edge/xeneon-ai-dashboard-hook", event: .stop)
        #expect(command == "[ -x '/opt/edge/xeneon-ai-dashboard-hook' ] || exit 0; exec '/opt/edge/xeneon-ai-dashboard-hook' hook Stop")
    }
}
