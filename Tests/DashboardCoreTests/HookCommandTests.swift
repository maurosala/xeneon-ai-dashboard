import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Runs the built `xeneon-ai-dashboard-hook` binary. Every run gets temp-dir overrides for the data dir, the Claude
/// settings file and the Codex hooks file, so the real `~/.claude/settings.json` and `~/.codex/hooks.json` are never touched.
final class HookCommandTests {
    private struct Run {
        let status: Int32
        let stdout: Data
        let stderr: Data
        /// From launch to exit.
        let elapsed: TimeInterval
        var text: String { String(decoding: stdout, as: UTF8.self) }
    }

    private let root: URL
    private let dataDir: URL
    private let settings: URL
    private let codexHooks: URL
    private let antigravityHooks: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("hook-cli-\(UUID().uuidString)", isDirectory: true)
        dataDir = root.appendingPathComponent("data/nested", isDirectory: true)
        settings = root.appendingPathComponent("claude/settings.json")
        codexHooks = root.appendingPathComponent("codex/hooks.json")
        antigravityHooks = root.appendingPathComponent("gemini/config/hooks.json")
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private static func binaryURL() throws -> URL {
        let name = "xeneon-ai-dashboard-hook"
        let besideTests = Bundle.module.bundleURL.deletingLastPathComponent().appendingPathComponent(name)
        let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let candidates = [besideTests, packageRoot.appendingPathComponent(".build/debug/\(name)")]
        let found = candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
        return try #require(found, "build the package first: \(candidates.map(\.path))")
    }

    /// No run may outlive the relay's deadline by this much: past it, the watchdog kills it and the test fails.
    private static let watchdogTimeout = AppConstants.hookRelayDeadline + 3

    /// stderr goes to a file under `root` (never under a data dir a test scans). `keepsStdinOpen` leaves stdin open
    /// until the process has exited, as a hung agent would.
    private func run(
        _ arguments: [String], stdin: Data = Data(), dataDir: URL? = nil, executable: URL? = nil,
        keepsStdinOpen: Bool = false
    ) throws -> Run {
        let process = Process()
        process.executableURL = try executable ?? Self.binaryURL()
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["XENEON_AI_DASHBOARD_DATA_DIR"] = (dataDir ?? self.dataDir).path
        environment["XENEON_AI_DASHBOARD_CLAUDE_SETTINGS"] = settings.path
        environment["XENEON_AI_DASHBOARD_CODEX_HOOKS"] = codexHooks.path
        environment["XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS"] = antigravityHooks.path
        process.environment = environment
        let input = Pipe(), output = Pipe()
        let errorFile = root.appendingPathComponent("stderr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data().write(to: errorFile)
        let errorHandle = try FileHandle(forWritingTo: errorFile)
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errorHandle
        // A killed child must make the stdin write fail with EPIPE, not kill the test runner with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        let start = Date()
        do {
            try process.run()
        } catch {
            try? errorHandle.close()
            throw error
        }
        try errorHandle.close()
        let watchdog = ProcessWatchdog(pid: process.processIdentifier, timeout: Self.watchdogTimeout)
        try input.fileHandleForWriting.write(contentsOf: stdin)
        if !keepsStdinOpen { try input.fileHandleForWriting.close() }
        let stdout = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        let elapsed = Date().timeIntervalSince(start)
        #expect(!watchdog.finish(), "watchdog killed \(arguments) after \(Self.watchdogTimeout) s")
        if keepsStdinOpen { try input.fileHandleForWriting.close() }
        let stderr = try Data(contentsOf: errorFile)
        try FileManager.default.removeItem(at: errorFile)
        return Run(status: process.terminationStatus, stdout: stdout, stderr: stderr, elapsed: elapsed)
    }

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func saveOriginalStatusLine(command: String) throws {
        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        let json = try JSONSerialization.data(withJSONObject: ["type": "command", "command": command])
        try json.write(to: dataDir.appendingPathComponent("original-statusline.json"))
    }

    /// A copy of the built binary at another path, as if the app had been moved.
    private func binaryCopy(in folder: String) throws -> URL {
        let directory = root.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent("xeneon-ai-dashboard-hook")
        try FileManager.default.copyItem(at: try Self.binaryURL(), to: copy)
        return copy.resolvingSymlinksInPath()
    }

    /// The guarded command `setup` / `install` write: a no-op once the binary is gone.
    private func guarded(_ binary: String, _ arguments: String) -> String {
        let quoted = ShellSyntax.quoted(binary)
        return "[ -x \(quoted) ] || exit 0; exec \(quoted) \(arguments)"
    }

    /// The Antigravity form: the guard prints `line` when the binary is gone (Ruling F-1).
    private func guarded(_ binary: String, _ arguments: String, printing line: String) -> String {
        let quoted = ShellSyntax.quoted(binary)
        return "[ -x \(quoted) ] || { printf '%s\\n' '\(line)'; exit 0; }; exec \(quoted) \(arguments)"
    }

    private func object(at url: URL) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? NSDictionary)
    }

    // MARK: hook

    @Test func hookAppendsOneLinePerCall() throws {
        let payload = #"{"session_id":"s1","cwd":"/Users/example/dev/proj","tool_name":"Read"}"#
        #expect(try run(["hook", "PreToolUse"], stdin: Data(payload.utf8)).status == 0)
        #expect(try run(["hook", "Stop"], stdin: Data("not json\nat all".utf8)).status == 0)

        let text = try String(contentsOf: dataDir.appendingPathComponent("hook-events.jsonl"), encoding: .utf8)
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.count == 2)
        let event = try #require(HookEventParser.parse(line: lines[0]))
        #expect(event.kind == .toolStarted("Read"))
        #expect(event.sessionId == "s1")
        #expect(event.project == "proj")
        #expect(abs(event.timestamp.timeIntervalSinceNow) < 60)
        let raw = try #require(JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
        #expect(raw["event"] as? String == "Stop")
        #expect((raw["payload"] as? [String: Any])?.isEmpty == true)   // free text is never stored
    }

    @Test func hookStoresOnlyTheFieldsTheDashboardReads() throws {
        let payload: [String: Any] = [
            "session_id": "s1", "cwd": "/a/p", "hook_event_name": "PreToolUse", "tool_name": "Bash",
            "tool_input": ["command": "echo secret"], "prompt": "my private prompt", "transcript_path": "/x.jsonl",
            "agent_id": "a1", "notification_type": "permission_prompt", "message": "m",
        ]
        #expect(try run(["hook", "PreToolUse"], stdin: JSONSerialization.data(withJSONObject: payload)).status == 0)

        let text = try String(contentsOf: dataDir.appendingPathComponent("hook-events.jsonl"), encoding: .utf8)
        let raw = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let stored = try #require(raw["payload"] as? [String: Any])
        #expect(Set(stored.keys) == ["session_id", "cwd", "hook_event_name", "tool_name", "agent_id", "notification_type", "message"])
        #expect(!text.contains("secret") && !text.contains("private prompt"))
        #expect(raw["ts"] is Double)
    }

    private func recordedLines(in dataDir: URL? = nil) throws -> [[String: Any]] {
        let file = (dataDir ?? self.dataDir).appendingPathComponent("hook-events.jsonl")
        let text = try String(contentsOf: file, encoding: .utf8)
        return try text.split(separator: "\n").map { try #require(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]) }
    }

    @Test func codexStopPrintsEmptyJSONAndExitsZero() throws {
        let result = try run(["hook", "codex", "Stop"], stdin: Data(#"{"session_id":"s1","turn_id":"t"}"#.utf8))
        #expect(result.status == 0)
        #expect(result.text == "{}\n")
        let line = try #require(try recordedLines().first)
        #expect(line["provider"] as? String == "codex")
        #expect(line["event"] as? String == "Stop")
    }

    @Test func codexPreToolUsePrintsNothing() throws {
        let result = try run(["hook", "codex", "PreToolUse"], stdin: Data(#"{"session_id":"s1","tool_name":"Bash","tool_input":{"command":"x"}}"#.utf8))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
    }

    /// Ruling R6: `reason` (on a Codex `PermissionRequest` it may quote commands or paths) is never stored, nor are
    /// prompts and tool inputs; the Codex-only fields the dashboard may read are kept.
    @Test func codexHookStoresOnlyKeptFieldsAndNoReason() throws {
        let payload: [String: Any] = [
            "session_id": "s1", "cwd": "/a/p", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
            "turn_id": "t1", "source": "startup", "agent_type": "worker",
            "reason": "run rm -rf /secret/path", "tool_input": ["command": "rm -rf /secret/path"],
            "prompt": "my private prompt", "transcript_path": "/x.jsonl", "last_assistant_message": "private reply",
        ]
        let stdin = try JSONSerialization.data(withJSONObject: payload)
        #expect(try run(["hook", "codex", "PermissionRequest"], stdin: stdin).status == 0)

        let line = try #require(try recordedLines().first)
        let stored = try #require(line["payload"] as? [String: Any])
        #expect(Set(stored.keys) == ["session_id", "cwd", "hook_event_name", "tool_name", "turn_id", "source", "agent_type"])
        let text = try String(contentsOf: dataDir.appendingPathComponent("hook-events.jsonl"), encoding: .utf8)
        #expect(!text.contains("secret") && !text.contains("private"))
    }

    @Test func oversizedStdinStillExitsZeroAndRecordsEmptyPayload() throws {
        let big = Data(#"{"session_id":"s1","prompt":""#.utf8) + Data(repeating: 0x61, count: 2 * 1024 * 1024) + Data(#""}"#.utf8)
        let result = try run(["hook", "codex", "Stop"], stdin: big)
        #expect(result.status == 0)
        let line = try #require(try recordedLines().first)
        #expect((line["payload"] as? [String: Any])?.isEmpty == true)
    }

    @Test func legacyHookEventFormStillRecordsClaude() throws {
        #expect(try run(["hook", "Stop"], stdin: Data(#"{"session_id":"s1"}"#.utf8)).stdout.isEmpty)
        let line = try #require(try recordedLines().first)
        #expect(line["provider"] == nil)
        #expect(try HookEventParser.parse(line: String(decoding: JSONSerialization.data(withJSONObject: line), as: UTF8.self))?.provider == .claude)
    }

    @Test func hookExitsZeroWhenDataDirUnwritable() throws {
        let blocker = root.appendingPathComponent("not-a-directory")
        try Data("x".utf8).write(to: blocker)
        let result = try run(["hook", "Stop"], stdin: Data(#"{"session_id":"s"}"#.utf8),
                             dataDir: blocker.appendingPathComponent("data"))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
    }

    // MARK: hook claude: request text over the socket (phase 4)

    private static let questionSession = "33333333-cccc-4ddd-8eee-000000000003"

    private func claudeStdin(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/claude/hook-stdin"))
        return try Data(contentsOf: url)
    }

    private func claudeStdin(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["session_id": Self.questionSession].merging(object) { $1 })
    }

    private static func socket(in directory: ShortTempDirectory) -> URL {
        directory.url.appendingPathComponent(AppConstants.requestSocketFileName)
    }

    private static func startedListener(in directory: ShortTempDirectory, into inbox: Inbox) throws -> RequestTextListener {
        let listener = RequestTextListener(socket: socket(in: directory)) { inbox.add($0) }
        try listener.start()
        return listener
    }

    /// Review Focus 1: whatever goes wrong, `hook PermissionRequest` prints nothing, exits 0 and ends in time.
    @Test func permissionRequestNeverDecides() throws {
        let request = try claudeStdin("permission-request-bash")
        let big = Data(#"{"session_id":"s1","tool_name":"Bash","tool_input":{"command":""#.utf8)
            + Data(repeating: 0x61, count: 2 * 1024 * 1024) + Data(#""}}"#.utf8)
        let blocker = root.appendingPathComponent("not-a-directory")
        try Data("x".utf8).write(to: blocker)
        let noSocket = try ShortTempDirectory()
        let silentDirectory = try ShortTempDirectory()
        let silent = try SilentListener(at: Self.socket(in: silentDirectory))
        defer { silent.close() }
        let arguments = ["hook", "PermissionRequest"]
        let cases: [(name: String, run: Run)] = [
            ("2 MiB stdin", try run(arguments, stdin: big, dataDir: noSocket.url)),
            ("invalid JSON", try run(arguments, stdin: Data("{ not json".utf8), dataDir: noSocket.url)),
            ("unwritable data dir", try run(arguments, stdin: request, dataDir: blocker.appendingPathComponent("data"))),
            ("no socket", try run(arguments, stdin: request, dataDir: noSocket.url)),
            ("listener that never reads", try run(arguments, stdin: request, dataDir: silentDirectory.url)),
            ("stdin never closes", try run(arguments, stdin: request, dataDir: noSocket.url, keepsStdinOpen: true)),
        ]
        for (name, result) in cases {
            #expect(result.status == 0, "\(name)")
            #expect(result.stdout.isEmpty, "\(name)")
            #expect(result.elapsed < AppConstants.hookRelayDeadline + 1, "\(name)")
        }
    }

    @Test func relayDeliversQuestionTextToListener() async throws {
        let directory = try ShortTempDirectory()
        let inbox = Inbox()
        let listener = try Self.startedListener(in: directory, into: inbox)
        defer { listener.stop() }

        let result = try run(["hook", "PreToolUse"], stdin: claudeStdin("pre-tool-ask-user-question"), dataDir: directory.url)
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)

        let text = try #require(await inbox.wait(for: 1).first)
        #expect(text.kind == .question)
        #expect(text.sessionId == Self.questionSession)
        #expect(text.questions.map(\.question) == ["Which database should the service use?", "Which extras do you want?"])
        let line = try #require(try recordedLines(in: directory.url).first)
        let recordedAt = try #require(line["ts"] as? Double)
        #expect(abs(text.observedAt.timeIntervalSince1970 - recordedAt) < 1e-6)   // one `now` for both
    }

    @Test func otherToolPreToolUseSendsNothing() async throws {
        let directory = try ShortTempDirectory()
        let inbox = Inbox()
        let listener = try Self.startedListener(in: directory, into: inbox)
        defer { listener.stop() }

        let read = try claudeStdin(["tool_name": "Read", "tool_input": ["file_path": "/a/b.swift"]])
        #expect(try run(["hook", "PreToolUse"], stdin: read, dataDir: directory.url).status == 0)
        // A question afterwards proves the channel works, so the absence above means something.
        #expect(try run(["hook", "PreToolUse"], stdin: claudeStdin("pre-tool-ask-user-question"), dataDir: directory.url).status == 0)

        _ = await inbox.wait(for: 1)
        try await Task.sleep(for: .milliseconds(300))
        #expect(inbox.all.map(\.kind) == [.question])
        #expect(try recordedLines(in: directory.url).count == 2)
    }

    /// Review Focus 2: the request text reaches the listener, never a file or stderr; the lines keep only kept fields.
    @Test func requestTextNeverReachesDiskOrStderr() async throws {
        let marker = "MARKER-5e1f0c"
        let stdins: [(event: String, stdin: Data)] = [
            ("PreToolUse", try claudeStdin([
                "tool_name": "AskUserQuestion",
                "tool_input": ["questions": [[
                    "question": "Pick \(marker)?", "header": "H \(marker)",
                    "options": [["label": "L \(marker)", "description": "d"]],
                ]]],
            ])),
            ("PermissionRequest", try claudeStdin(["tool_name": "ExitPlanMode", "tool_input": ["plan": "# Plan \(marker)"]])),
            ("PermissionRequest", try claudeStdin(["tool_name": "Bash", "tool_input": ["command": "echo \(marker)"]])),
            ("StopFailure", try claudeStdin(["error": "rate_limit", "error_details": "429 \(marker)"])),
        ]
        let directory = try ShortTempDirectory()
        let inbox = Inbox()
        let listener = try Self.startedListener(in: directory, into: inbox)
        defer { listener.stop() }
        let blocker = root.appendingPathComponent("not-a-directory")
        try Data("x".utf8).write(to: blocker)

        var stderr = Data()
        for (event, stdin) in stdins {
            stderr += try run(["hook", event], stdin: stdin, dataDir: directory.url).stderr
            stderr += try run(["hook", event], stdin: stdin, dataDir: blocker.appendingPathComponent("data")).stderr
        }

        let received = await inbox.wait(for: stdins.count)
        #expect(received.count == stdins.count)
        let encoder = JSONEncoder()
        for text in received {   // the channel did carry the marker: its absence below is meaningful
            #expect(String(decoding: try encoder.encode(text), as: UTF8.self).contains(marker))
        }
        #expect(!stderr.isEmpty)   // the unwritable runs warned
        #expect(!String(decoding: stderr, as: UTF8.self).contains(marker))
        let files = try #require(FileManager.default.enumerator(at: directory.url, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
        #expect(Set(files.map(\.lastPathComponent)) == ["hook-events.jsonl", "hook-events.jsonl.lock"])
        #expect(try Data(contentsOf: directory.url.appendingPathComponent("hook-events.jsonl.lock")).isEmpty)
        for file in files {
            #expect(!String(decoding: try Data(contentsOf: file), as: UTF8.self).contains(marker), "\(file.lastPathComponent)")
        }
        for line in try recordedLines(in: directory.url) {
            let payload = try #require(line["payload"] as? [String: Any])
            #expect(Set(payload.keys).isSubset(of: ClaudeIntegrationKeys.keptPayloadFields))
        }
    }

    @Test func relayExitsWithinDeadlineWhenStdinStaysOpen() throws {
        let directory = try ShortTempDirectory()
        let claude = try run(["hook", "PermissionRequest"], stdin: claudeStdin("permission-request-bash"),
                             dataDir: directory.url, keepsStdinOpen: true)
        #expect(claude.status == 0)
        #expect(claude.stdout.isEmpty)
        #expect(claude.elapsed >= AppConstants.hookRelayDeadline)   // it was the deadline, not stdin's end
        #expect(claude.elapsed < 3)

        // Antigravity still gets its answer (the relay never blocks one of its tools).
        let antigravity = try run(["hook", "antigravity", "PreToolUse"], stdin: Data(Self.antigravityPreToolUse.utf8),
                                  dataDir: directory.url, keepsStdinOpen: true)
        #expect(antigravity.status == 0)
        #expect(antigravity.text == Self.antigravityAllow)
        #expect(antigravity.elapsed < 3)
    }

    // MARK: hook antigravity

    private static let antigravityAllow = "{\"decision\":\"allow\"}\n"
    private static let antigravityPreToolUse =
        #"{"conversationId":"c1","hookEventName":"PreToolUse","toolCall":{"id":"t1","name":"run_command","args":{"CommandLine":"echo private"}}}"#

    /// Review Focus 4: the relay never blocks an Antigravity tool, whatever goes wrong on our side.
    @Test func preToolUseAlwaysAllowsAndExitsZero() throws {
        let big = Data(#"{"conversationId":"c1","lastUserInput":""#.utf8) + Data(repeating: 0x61, count: 2 * 1024 * 1024) + Data(#""}"#.utf8)
        let blocker = root.appendingPathComponent("not-a-directory")
        try Data("x".utf8).write(to: blocker)
        let runs = [
            try run(["hook", "antigravity", "PreToolUse"], stdin: Data(Self.antigravityPreToolUse.utf8)),
            try run(["hook", "antigravity", "PreToolUse"], stdin: big),
            try run(["hook", "antigravity", "PreToolUse"], stdin: Data("not json {".utf8)),
            try run(["hook", "antigravity", "PreToolUse"]),
            try run(["hook", "antigravity", "PreToolUse"], stdin: Data(Self.antigravityPreToolUse.utf8),
                    dataDir: blocker.appendingPathComponent("data")),
        ]
        for (index, result) in runs.enumerated() {
            #expect(result.status == 0, "run \(index)")
            #expect(result.text == Self.antigravityAllow, "run \(index)")
        }
        let lines = try recordedLines()
        #expect(lines.count == 4)
        #expect((lines[1]["payload"] as? [String: Any])?.isEmpty == true)   // oversized
        #expect((lines[2]["payload"] as? [String: Any])?.isEmpty == true)   // invalid JSON
    }

    @Test func otherAntigravityEventsPrintEmptyJSON() throws {
        for event in ["SessionStart", "PreInvocation", "PostInvocation", "PostToolUse", "Stop", "Bogus"] {
            let result = try run(["hook", "antigravity", event], stdin: Data(#"{"conversationId":"c1"}"#.utf8))
            #expect(result.status == 0, "\(event)")
            #expect(result.text == "{}\n", "\(event)")
        }
        let missingEvent = try run(["hook", "antigravity"], stdin: Data(#"{"conversationId":"c1"}"#.utf8))
        #expect(missingEvent.status == 0)
        #expect(missingEvent.text == "{}\n")
    }

    @Test func antigravityLineHasProvider() throws {
        #expect(try run(["hook", "antigravity", "PreToolUse"], stdin: Data(Self.antigravityPreToolUse.utf8)).status == 0)
        let line = try #require(try recordedLines().first)
        #expect(line["provider"] as? String == "antigravity")
        #expect(line["event"] as? String == "PreToolUse")
        let payload = try #require(line["payload"] as? [String: Any])
        #expect(payload["toolCall"] as? [String: String] == ["id": "t1", "name": "run_command"])
        #expect(payload["surface"] as? String == "unknown")
        let text = try String(contentsOf: dataDir.appendingPathComponent("hook-events.jsonl"), encoding: .utf8)
        #expect(!text.contains("private"))
        let event = try #require(HookEventParser.parse(line: text.trimmingCharacters(in: .newlines)))
        #expect(event.provider == .antigravity && event.kind == .toolStarted("run_command"))
    }

    // MARK: statusline

    @Test func statuslineOutputMatchesOriginalCommand() throws {
        try saveOriginalStatusLine(command: "echo hello")
        // A directory where the limits file should go makes the save fail.
        try FileManager.default.createDirectory(at: dataDir.appendingPathComponent("claude-limits.json"), withIntermediateDirectories: true)
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.text == "hello\n")
    }

    @Test func statuslineForwardsStdinAndSavesLimits() throws {
        try saveOriginalStatusLine(command: "cat")
        let input = try fixture("statusline-input")
        let result = try run(["statusline"], stdin: input)
        #expect(result.status == 0)
        #expect(result.stdout == input)

        let saved = try Data(contentsOf: dataDir.appendingPathComponent("claude-limits.json"))
        let limits = try #require(ClaudeLimitsParser.parse(data: saved, observedAt: .distantPast))
        #expect(limits.fiveHour?.usedPercent == 62)
        #expect(limits.weekly?.resetsAt == Date(timeIntervalSince1970: 1_796_981_097))
        #expect(abs(limits.observedAt.timeIntervalSinceNow) < 60)
    }

    @Test func statuslineWithoutLimitsLeavesNoFile() throws {
        try saveOriginalStatusLine(command: "printf ok")
        let result = try run(["statusline"], stdin: try fixture("statusline-input-no-limits"))
        #expect(result.text == "ok")
        #expect(!FileManager.default.fileExists(atPath: dataDir.appendingPathComponent("claude-limits.json").path))
    }

    @Test func statuslineWithoutOriginalPrintsNothing() throws {
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
    }

    @Test func statuslineKillsSlowOriginalCommand() throws {
        try saveOriginalStatusLine(command: "sleep 10; echo late")
        let start = Date()
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
        #expect(Date().timeIntervalSince(start) < 5)
    }

    // MARK: install / uninstall

    @Test func installThenUninstallRestoresSettingsFile() throws {
        let original: [String: Any] = [
            "model": "opus",
            "hooks": ["PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "guard.sh"]]]]],
            "statusLine": ["type": "command", "command": "~/.claude/statusline.sh"],
        ]
        let originalBytes = try JSONSerialization.data(withJSONObject: original, options: [.prettyPrinted])
        try originalBytes.write(to: settings)
        let backup = URL(fileURLWithPath: settings.path + ".xeneon-ai-dashboard.bak")
        let savedStatusLine = dataDir.appendingPathComponent("original-statusline.json")

        #expect(try run(["install"]).status == 0)
        #expect(try Data(contentsOf: backup) == originalBytes)
        #expect(try object(at: savedStatusLine) == original["statusLine"] as? NSDictionary)
        let installed = try object(at: settings)
        let statusLine = try #require(installed["statusLine"] as? [String: Any])
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        #expect(statusLine["command"] as? String == guarded(binary, "statusline"))

        #expect(try run(["install"]).status == 0)
        #expect(try object(at: settings) == installed)
        #expect(try Data(contentsOf: backup) == originalBytes)
        #expect(try object(at: savedStatusLine) == original["statusLine"] as? NSDictionary)

        #expect(try run(["uninstall"]).status == 0)
        #expect(try object(at: settings) == original as NSDictionary)
        #expect(!FileManager.default.fileExists(atPath: savedStatusLine.path))
    }

    @Test func installCreatesMissingSettingsAndUninstallEmptiesIt() throws {
        #expect(try run(["install"]).status == 0)
        #expect(try object(at: settings)["statusLine"] != nil)
        #expect(try run(["uninstall"]).status == 0)
        #expect(try object(at: settings) == [:] as NSDictionary)
    }

    @Test func installRefusesUnparseableSettings() throws {
        let broken = Data("{ not json".utf8)
        try broken.write(to: settings)
        #expect(try run(["install"]).status != 0)
        #expect(try Data(contentsOf: settings) == broken)
    }

    @Test func quotaBinaryReportsStoredSourcesAndExitCodes() throws {
        let newDatabase = try run(["quota", "--json"])
        #expect(newDatabase.status == 1)
        #expect(newDatabase.stdout.isEmpty)
        #expect(!newDatabase.stderr.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: dataDir.path))

        let invalid = try run(["quota", "--provider", "unknown"])
        #expect(invalid.status == 2)
        #expect(invalid.stdout.isEmpty)
        #expect(!invalid.stderr.isEmpty)

        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        let store = try UsageStore(databaseURL: dataDir.appendingPathComponent(AppConstants.databaseFileName))
        let now = Date()
        for (source, usedPercent) in [(QuotaSource.anthropicAPI, 80.0), (.statusLine, 20.0)] {
            let window = LimitWindow(usedPercent: usedPercent, windowMinutes: 300, resetsAt: now.addingTimeInterval(3600))
            try store.saveReading(.init(provider: .claude, fiveHour: window, weekly: nil, observedAt: now, source: source))
        }

        let result = try run(["quota", "--provider", "claude", "--json"])
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let json = try #require(JSONSerialization.jsonObject(with: result.stdout) as? [String: Any])
        let providers = try #require(json["providers"] as? [[String: Any]])
        #expect(providers.count == 1)
        #expect(providers.first?["source"] as? String == "anthropicAPI")
        let window = try #require(providers.first?["fiveHour"] as? [String: Any])
        #expect(window["remainingPercent"] as? Double == 20)
        #expect(providers.first?["sourcesDisagree"] as? Bool == true)
    }

    @Test func unknownSubcommandFails() throws {
        #expect(try run(["bogus"]).status != 0)
    }

    // MARK: setup / teardown

    private let codexEvents = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PermissionRequest", "Stop", "Interrupt", "SubagentStart", "SubagentStop",
    ]
    private let foreignCodexHooks = Data(#"{"description":"mine","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#.utf8)

    private func writeForeignCodexHooks() throws {
        try FileManager.default.createDirectory(at: codexHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        try foreignCodexHooks.write(to: codexHooks)
    }

    @Test func setupDryRunPrintsBothDiffsAndWritesNothing() throws {
        let result = try run(["setup", "--dry-run"])
        #expect(result.status == 0)
        #expect(result.text.contains("--- /dev/null\n+++ \(settings.path)\n"))
        #expect(result.text.contains("--- /dev/null\n+++ \(codexHooks.path)\n"))
        #expect(result.text.contains("hook codex PermissionRequest"))
        #expect(!result.text.contains("Apply to"))
        for url in [settings, codexHooks, dataDir] {
            #expect(!FileManager.default.fileExists(atPath: url.path), "\(url.path)")
        }
    }

    /// Mauro's phase-one file: six sync guarded groups without matcher. `setup` shows the upgrade and writes nothing.
    @Test func setupDryRunShowsAsyncUpgrade() throws {
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        var hooks: [String: Any] = [:]
        for event in ["UserPromptSubmit", "PreToolUse", "Notification", "Stop", "SessionStart", "SessionEnd"] {
            hooks[event] = [["hooks": [["type": "command", "command": guarded(binary, "hook \(event)"), "timeout": 5]]]]
        }
        let phaseOne: [String: Any] = ["hooks": hooks, "statusLine": ["type": "command", "command": guarded(binary, "statusline")]]
        let original = try JSONSerialization.data(withJSONObject: phaseOne, options: [.prettyPrinted, .sortedKeys])
        try original.write(to: settings)
        let result = try run(["setup", "--only", "claude", "--dry-run"])
        #expect(result.status == 0)
        #expect(result.text.contains(#""async" : true"#))
        #expect(result.text.contains("\"PermissionRequest\""))
        #expect(try Data(contentsOf: settings) == original)
    }

    /// A hand-formatted settings file: the note comes right before its diff, which shows only our additions.
    @Test func setupDryRunNotesAReformattedFileBeforeItsDiff() throws {
        try Data("{\n  \"model\": \"opus\"\n}\n".utf8).write(to: settings)
        let result = try run(["setup", "--only", "claude", "--dry-run"])
        #expect(result.status == 0)
        #expect(result.text.hasPrefix(SetupCopy.reformatNote + "\n--- \(settings.path)\n"))
        #expect(!result.text.contains(#""model": "#))   // the raw spacing never shows: the diff starts from our format
    }

    @Test func setupOnlyCodexWithYesWritesHooksJSON() throws {
        let result = try run(["setup", "--only", "codex", "--yes"])
        #expect(result.status == 0)
        #expect(!result.text.contains(settings.path))
        #expect(result.text.contains("Codex: open Codex and run /hooks to approve the new hooks."))
        #expect(!FileManager.default.fileExists(atPath: settings.path))

        let hooks = try #require(try object(at: codexHooks)["hooks"] as? [String: Any])
        #expect(Set(hooks.keys) == Set(codexEvents))
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        let stop = try #require((hooks["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])
        #expect(stop.first?["command"] as? String == guarded(binary, "hook codex Stop"))

        let again = try run(["setup", "--only", "codex", "--yes"])
        #expect(again.status == 0)
        #expect(again.text.contains("Codex: already configured"))
    }

    @Test func setupDryRunShowsAntigravityDiffAndWritesNothing() throws {
        let result = try run(["setup", "--only", "antigravity", "--dry-run"])
        #expect(result.status == 0)
        #expect(result.text.contains("--- /dev/null\n+++ \(antigravityHooks.path)\n"))
        for event in ["SessionStart", "PreInvocation", "PostInvocation", "Stop", "PreToolUse", "PostToolUse"] {
            #expect(result.text.contains("hook antigravity \(event)"), "\(event)")
        }
        #expect(!result.text.contains("Apply to"))
        #expect(!result.text.contains(settings.path) && !result.text.contains(codexHooks.path))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("gemini").path))
        #expect(!FileManager.default.fileExists(atPath: dataDir.path))
    }

    @Test func setupOnlyAntigravityWithYesWritesHooksJSON() throws {
        let result = try run(["setup", "--only", "antigravity", "--yes"])
        #expect(result.status == 0)
        #expect(result.text.contains("Antigravity: the hooks apply to new conversations."))
        #expect(!result.text.contains("Codex: open"))
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        #expect(!FileManager.default.fileExists(atPath: codexHooks.path))

        let ours = try #require(try object(at: antigravityHooks)["xeneon-ai-dashboard"] as? [String: Any])
        #expect(Set(ours.keys) == ["enabled", "SessionStart", "PreInvocation", "PostInvocation", "Stop", "PreToolUse", "PostToolUse"])
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        let stop = try #require(ours["Stop"] as? [[String: Any]])
        #expect(stop.first?["command"] as? String == guarded(binary, "hook antigravity Stop", printing: "{}"))
        #expect(stop.first?["timeout"] as? Int == 5)

        let again = try run(["setup", "--only", "antigravity", "--yes"])
        #expect(again.text.contains("Antigravity: already configured"))
        #expect(!again.text.contains("new conversations"))
    }

    @Test func teardownOnlyAntigravityKeepsForeignEntries() throws {
        let foreign = Data(#"{"my-lint":{"Stop":[{"type":"command","command":"say done"}]}}"#.utf8)
        try FileManager.default.createDirectory(at: antigravityHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        try foreign.write(to: antigravityHooks)
        #expect(try run(["setup", "--only", "antigravity", "--yes"]).status == 0)
        #expect(try object(at: antigravityHooks)["xeneon-ai-dashboard"] != nil)

        let result = try run(["teardown", "--only", "antigravity", "--yes"])
        #expect(result.status == 0)
        #expect(!result.text.contains("new conversations"))
        #expect(try object(at: antigravityHooks) == JSONSerialization.jsonObject(with: foreign) as? NSDictionary)
        #expect(try Data(contentsOf: URL(fileURLWithPath: antigravityHooks.path + ".xeneon-ai-dashboard.bak")) == foreign)
    }

    @Test func setupAnswerNoLeavesFiles() throws {
        let settingsBytes = Data(#"{"model":"opus"}"#.utf8)
        try settingsBytes.write(to: settings)
        try writeForeignCodexHooks()

        let result = try run(["setup"], stdin: Data("n\n".utf8))   // "n" for Claude, end of input for Codex
        #expect(result.status == 0)
        #expect(result.text.contains("Apply to \(settings.path)? [y/N] "))
        #expect(result.text.contains("Apply to \(codexHooks.path)? [y/N] "))
        #expect(try Data(contentsOf: settings) == settingsBytes)
        #expect(try Data(contentsOf: codexHooks) == foreignCodexHooks)
        #expect(!FileManager.default.fileExists(atPath: dataDir.path))
    }

    @Test func setupAnswersArePerTarget() throws {
        let result = try run(["setup"], stdin: Data("no\n  Yes \n".utf8))
        #expect(result.status == 0)
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        #expect(try object(at: codexHooks)["hooks"] != nil)
    }

    /// The prompt is English now: the old Italian "s" no longer applies.
    @Test func setupItalianYesIsNoLongerAccepted() throws {
        let settingsBytes = Data(#"{"model":"opus"}"#.utf8)
        try settingsBytes.write(to: settings)

        let result = try run(["setup", "--only", "claude"], stdin: Data("s\n".utf8))

        #expect(result.status == 0)
        #expect(result.text.contains(SetupCopy.skipped(.claude)))
        #expect(try Data(contentsOf: settings) == settingsBytes)
    }

    @Test func teardownOnlyCodexRestoresForeignHooks() throws {
        try writeForeignCodexHooks()
        #expect(try run(["setup", "--only", "codex", "--yes"]).status == 0)
        #expect(try object(at: codexHooks) != JSONSerialization.jsonObject(with: foreignCodexHooks) as? NSDictionary)

        let result = try run(["teardown", "--only", "codex", "--yes"])
        #expect(result.status == 0)
        #expect(!result.text.contains("/hooks to approve"))
        #expect(try object(at: codexHooks) == JSONSerialization.jsonObject(with: foreignCodexHooks) as? NSDictionary)
        #expect(try Data(contentsOf: URL(fileURLWithPath: codexHooks.path + ".xeneon-ai-dashboard.bak")) == foreignCodexHooks)
    }

    @Test func setupFailureOnOneTargetStillAppliesTheOther() throws {
        let broken = Data("{ not json".utf8)
        try broken.write(to: settings)
        let result = try run(["setup", "--yes"])
        #expect(result.status == EX_SOFTWARE)
        #expect(try Data(contentsOf: settings) == broken)
        #expect(try object(at: codexHooks)["hooks"] != nil)
    }

    @Test func setupRejectsBadArguments() throws {
        #expect(try run(["setup", "--only", "gemini"]).status == EX_USAGE)
        #expect(try run(["teardown", "--force"]).status == EX_USAGE)
        #expect(try run(["setup", "--only"]).status == EX_USAGE)
        #expect(!FileManager.default.fileExists(atPath: codexHooks.path))
    }

    // MARK: fix C1: path-independent wrapper detection and relay recursion guard

    @Test func installFromSecondPathKeepsRealOriginal() throws {
        let original: [String: Any] = [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "say done"]]]]],
            "statusLine": ["type": "command", "command": "~/.claude/statusline.sh"],
        ]
        try JSONSerialization.data(withJSONObject: original).write(to: settings)
        let pathA = try binaryCopy(in: "A dir")
        let pathB = try binaryCopy(in: "B")
        let savedStatusLine = dataDir.appendingPathComponent("original-statusline.json")

        #expect(try run(["install"], executable: pathA).status == 0)
        #expect(try run(["install"], executable: pathB).status == 0)
        #expect(try object(at: savedStatusLine) == original["statusLine"] as? NSDictionary)
        let installed = try object(at: settings)
        let text = String(decoding: try JSONSerialization.data(withJSONObject: installed), as: UTF8.self)
        #expect(!text.contains("A dir"))
        #expect((installed["statusLine"] as? [String: Any])?["command"] as? String == guarded(pathB.path, "statusline"))

        #expect(try run(["uninstall"], executable: pathB).status == 0)
        #expect(try object(at: settings) == original as NSDictionary)
    }

    @Test func statuslineRefusesWrapperOriginal() throws {
        try saveOriginalStatusLine(command: "'\(try Self.binaryURL().path)' statusline")
        let start = Date()
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test func statuslineRefusesGuardedWrapperOriginal() throws {
        try saveOriginalStatusLine(command: guarded(try Self.binaryURL().path, "statusline"))
        let start = Date()
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.stdout.isEmpty)
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    /// Files written by an older version, with unguarded commands: `setup` rewrites them guarded, `teardown` removes them.
    @Test func setupMigratesLegacyUnguardedCommandsAndTeardownRemovesThem() throws {
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        let legacySettings: [String: Any] = [
            "hooks": ["Stop": [["hooks": [
                ["type": "command", "command": "say done"],
                ["type": "command", "command": "'\(binary)' hook Stop", "timeout": 5],
            ]]]],
            "statusLine": ["type": "command", "command": "'\(binary)' statusline"],
        ]
        try JSONSerialization.data(withJSONObject: legacySettings).write(to: settings)
        try saveOriginalStatusLine(command: "~/.claude/statusline.sh")
        try FileManager.default.createDirectory(at: codexHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        let legacyCodex: [String: Any] = ["hooks": ["Stop": [["hooks": [
            ["type": "command", "command": "'\(binary)' hook codex Stop", "async": true, "timeout": 5],
        ]]]]]
        try JSONSerialization.data(withJSONObject: legacyCodex).write(to: codexHooks)

        #expect(try run(["setup", "--yes"]).status == 0)
        let claude = try object(at: settings)
        #expect((claude["statusLine"] as? [String: Any])?["command"] as? String == guarded(binary, "statusline"))
        let stop = try #require((claude["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])
        let stopCommands = stop.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
        #expect(stopCommands == ["say done", guarded(binary, "hook Stop")])
        let codex = try #require(try object(at: codexHooks)["hooks"] as? [String: Any])
        let codexStop = try #require(codex["Stop"] as? [[String: Any]])
        let codexCommands = codexStop.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
        #expect(codexCommands == [guarded(binary, "hook codex Stop")])
        #expect(try object(at: dataDir.appendingPathComponent("original-statusline.json"))["command"] as? String
            == "~/.claude/statusline.sh")

        #expect(try run(["teardown", "--yes"]).status == 0)
        let restored = try object(at: settings)
        #expect((restored["statusLine"] as? [String: Any])?["command"] as? String == "~/.claude/statusline.sh")
        let restoredStop = (restored["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]] ?? []
        #expect(restoredStop.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
            == ["say done"])
        #expect(!FileManager.default.fileExists(atPath: codexHooks.path))
    }

    @Test func statuslineStopsNestedRelayViaEnvironmentMarker() throws {
        // The wrapper hides behind another word, so only the environment marker can stop the recursion.
        try saveOriginalStatusLine(command: "echo outer; '\(try Self.binaryURL().path)' statusline")
        let start = Date()
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        #expect(result.text == "outer\n")
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test func statuslineKillsWholeProcessGroupOnTimeout() throws {
        let pidFile = root.appendingPathComponent("grandchild.pid")
        // The grandchild ignores SIGTERM: only a SIGKILL sent to the whole group can stop it.
        try saveOriginalStatusLine(command: "(trap '' TERM; sleep 30) & echo $! > '\(pidFile.path)'; wait")
        let result = try run(["statusline"], stdin: try fixture("statusline-input"))
        #expect(result.status == 0)
        let text = try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let pid = try #require(pid_t(text))
        let deadline = Date().addingTimeInterval(2)
        while kill(pid, 0) == 0, Date() < deadline { usleep(50_000) }
        let isAlive = kill(pid, 0) == 0
        if isAlive { killpg(getpgid(pid), SIGKILL) }   // never leave the sleeper behind
        #expect(!isAlive, "grandchild \(pid) outlived the timeout")
    }
}

/// Kills a child still running after `timeout` (SIGKILL), so a hung run fails instead of hanging the suite.
private final class ProcessWatchdog: Sendable {
    private struct State {
        var hasFired = false
        var isFinished = false
    }

    private let state = Mutex(State())

    init(pid: pid_t, timeout: TimeInterval) {
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [self] in
            let fires = state.withLock { state in
                guard !state.isFinished else { return false }
                state.hasFired = true
                return true
            }
            if fires { kill(pid, SIGKILL) }
        }
    }

    /// Disarms it (call once the child was reaped); true when it had fired.
    func finish() -> Bool {
        state.withLock { state in
            state.isFinished = true
            return state.hasFired
        }
    }
}
