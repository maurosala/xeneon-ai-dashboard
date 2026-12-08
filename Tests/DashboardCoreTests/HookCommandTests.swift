import Foundation
import Testing
@testable import DashboardCore

/// Runs the built `edge-dashboard-hook` binary. Every run gets temp-dir overrides for the data dir
/// and the Claude settings file, so the real `~/.claude/settings.json` is never touched.
final class HookCommandTests {
    private struct Run {
        let status: Int32
        let stdout: Data
        var text: String { String(decoding: stdout, as: UTF8.self) }
    }

    private let root: URL
    private let dataDir: URL
    private let settings: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("hook-cli-\(UUID().uuidString)", isDirectory: true)
        dataDir = root.appendingPathComponent("data/nested", isDirectory: true)
        settings = root.appendingPathComponent("claude/settings.json")
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private static func binaryURL() throws -> URL {
        let name = "edge-dashboard-hook"
        let besideTests = Bundle.module.bundleURL.deletingLastPathComponent().appendingPathComponent(name)
        let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let candidates = [besideTests, packageRoot.appendingPathComponent(".build/debug/\(name)")]
        let found = candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
        return try #require(found, "build the package first: \(candidates.map(\.path))")
    }

    private func run(_ arguments: [String], stdin: Data = Data(), dataDir: URL? = nil, executable: URL? = nil) throws -> Run {
        let process = Process()
        process.executableURL = try executable ?? Self.binaryURL()
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["EDGE_DASHBOARD_DATA_DIR"] = (dataDir ?? self.dataDir).path
        environment["EDGE_DASHBOARD_CLAUDE_SETTINGS"] = settings.path
        process.environment = environment
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: stdin)
        try input.fileHandleForWriting.close()
        let stdout = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return Run(status: process.terminationStatus, stdout: stdout)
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
        let copy = directory.appendingPathComponent("edge-dashboard-hook")
        try FileManager.default.copyItem(at: try Self.binaryURL(), to: copy)
        return copy.resolvingSymlinksInPath()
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

    private func recordedLines() throws -> [[String: Any]] {
        let text = try String(contentsOf: dataDir.appendingPathComponent("hook-events.jsonl"), encoding: .utf8)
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
        let backup = URL(fileURLWithPath: settings.path + ".edge-dashboard.bak")
        let savedStatusLine = dataDir.appendingPathComponent("original-statusline.json")

        #expect(try run(["install"]).status == 0)
        #expect(try Data(contentsOf: backup) == originalBytes)
        #expect(try object(at: savedStatusLine) == original["statusLine"] as? NSDictionary)
        let installed = try object(at: settings)
        let statusLine = try #require(installed["statusLine"] as? [String: Any])
        let binary = try Self.binaryURL().resolvingSymlinksInPath().path
        #expect(statusLine["command"] as? String == "'\(binary)' statusline")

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

    @Test func unknownSubcommandFails() throws {
        #expect(try run(["bogus"]).status != 0)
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
        #expect((installed["statusLine"] as? [String: Any])?["command"] as? String == "'\(pathB.path)' statusline")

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
