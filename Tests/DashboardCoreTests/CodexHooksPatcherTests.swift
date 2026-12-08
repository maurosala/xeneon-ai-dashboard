import Foundation
import Testing
@testable import DashboardCore

struct CodexHooksPatcherTests {
    private let bin = "/Users/example/Applications/EdgeDashboard.app/Contents/Resources/bin/edge-dashboard-hook"
    private let events = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PermissionRequest", "Stop", "Interrupt", "SubagentStart", "SubagentStop",
    ]
    private let foreignStop: [String: Any] = ["hooks": [["type": "command", "command": "say done"]]]
    private var foreign: [String: Any] { ["description": "mine", "hooks": ["Stop": [foreignStop]]] }

    private func equal(_ a: Any?, _ b: Any?) -> Bool {
        guard let a = a as? NSObject, let b = b as? NSObject else { return a == nil && b == nil }
        return a.isEqual(b)
    }

    private func groups(_ config: [String: Any], _ event: String) -> [[String: Any]] {
        (config["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
    }

    private func handlers(_ config: [String: Any], _ event: String) -> [[String: Any]] {
        groups(config, event).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
    }

    @Test func installAddsTenEventsAsyncExceptSessionEndWithCappedTimeouts() throws {
        let patched = CodexHooksPatcher.install(into: [:], hookBinary: bin)
        let hooks = try #require(patched["hooks"] as? [String: Any])
        #expect(Set(hooks.keys) == Set(events))
        for event in events {
            let eventGroups = groups(patched, event)
            #expect(eventGroups.count == 1, "\(event)")
            #expect(eventGroups.first?["matcher"] == nil, "\(event)")
            let isSessionEnd = event == "SessionEnd"
            let isCapped = isSessionEnd || event == "Interrupt"  // Codex clamps these two to 3 s
            let expected: [String: Any] = [
                "type": "command", "command": "'\(bin)' hook codex \(event)",
                "async": !isSessionEnd, "timeout": isCapped ? 3 : 5,
            ]
            #expect(equal(handlers(patched, event), [expected]), "\(event)")
        }
    }

    @Test func installIsIdempotent() {
        let once = CodexHooksPatcher.install(into: foreign, hookBinary: bin)
        let twice = CodexHooksPatcher.install(into: once, hookBinary: bin)
        #expect(equal(once, twice))
    }

    @Test func codexPatcherPreservesForeignHooksAndKeys() {
        let patched = CodexHooksPatcher.install(into: foreign, hookBinary: bin)
        #expect(equal(patched["description"], "mine"))
        let stop = groups(patched, "Stop")
        #expect(stop.count == 2)
        #expect(equal(stop.first, foreignStop))
        #expect(handlers(patched, "Stop").last?["command"] as? String == "'\(bin)' hook codex Stop")
    }

    @Test func staleBinaryPathIsReplaced() {
        let old = CodexHooksPatcher.install(into: foreign, hookBinary: "/old place/edge-dashboard-hook")
        let patched = CodexHooksPatcher.install(into: old, hookBinary: bin)
        for event in events {
            let commands = handlers(patched, event).compactMap { $0["command"] as? String }
            #expect(!commands.contains { $0.contains("/old place/") }, "\(event)")
            #expect(commands.filter { $0 == "'\(bin)' hook codex \(event)" }.count == 1, "\(event)")
        }
        #expect(equal(groups(patched, "Stop").first, foreignStop))
    }

    @Test func uninstallRemovesOnlyOursAndDeletesEmptyFile() {
        let restored = CodexHooksPatcher.uninstall(from: CodexHooksPatcher.install(into: foreign, hookBinary: bin))
        #expect(equal(restored, foreign))
        #expect(!CodexHooksPatcher.isEmpty(restored))

        let emptied = CodexHooksPatcher.uninstall(from: CodexHooksPatcher.install(into: [:], hookBinary: bin))
        #expect(CodexHooksPatcher.isEmpty(emptied))
        #expect(CodexHooksPatcher.isEmpty(["hooks": [String: Any]()]))
        #expect(!CodexHooksPatcher.isEmpty(["hooks": [String: Any](), "description": "mine"]))
    }

    @Test func uninstallKeepsForeignEntryInsideAMixedGroup() {
        let mixed: [String: Any] = ["hooks": ["Stop": [["hooks": [
            ["type": "command", "command": "say done"],
            ["type": "command", "command": "'\(bin)' hook codex Stop"],
        ]]]]]
        let restored = CodexHooksPatcher.uninstall(from: mixed)
        #expect(equal(handlers(restored, "Stop"), [["type": "command", "command": "say done"]]))
    }
}
