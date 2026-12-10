import Foundation
import Testing
@testable import DashboardCore

struct AntigravityHooksPatcherTests {
    private let bin = "/Users/example/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook"
    private let events = ["SessionStart", "PreInvocation", "PostInvocation", "Stop", "PreToolUse", "PostToolUse"]
    private let foreign: [String: Any] = [
        "my-lint": ["PreToolUse": [["matcher": "run_command", "hooks": [["type": "command", "command": "./lint.sh"]]]]],
    ]

    private func guarded(_ binary: String, _ event: String) -> String {
        let quoted = ShellSyntax.quoted(binary)
        let body = event == "PreToolUse" ? #"{"decision":"allow"}"# : "{}"
        return "[ -x \(quoted) ] || { printf '%s\\n' '\(body)'; exit 0; }; exec \(quoted) hook antigravity \(event)"
    }

    private func handler(_ binary: String, _ event: String) -> [String: Any] {
        ["type": "command", "command": guarded(binary, event), "timeout": 5]
    }

    private func equal(_ a: Any?, _ b: Any?) -> Bool {
        guard let a = a as? NSObject, let b = b as? NSObject else { return a == nil && b == nil }
        return a.isEqual(b)
    }

    private func entry(_ config: [String: Any]) -> [String: Any]? { config["xeneon-ai-dashboard"] as? [String: Any] }

    @Test func installAddsOurEntryWithSixEvents() throws {
        let patched = AntigravityHooksPatcher.install(into: [:], hookBinary: bin)
        #expect(Set(patched.keys) == ["xeneon-ai-dashboard"])
        let ours = try #require(entry(patched))
        #expect(Set(ours.keys) == Set(events + ["enabled"]))
        #expect(ours["enabled"] as? Bool == true)
        for event in events {
            let expected: Any = event.hasSuffix("ToolUse")
                ? [["matcher": "*", "hooks": [handler(bin, event)]]]
                : [handler(bin, event)]
            #expect(equal(ours[event], expected), "\(event)")
        }
    }

    @Test func installIsIdempotent() {
        let once = AntigravityHooksPatcher.install(into: foreign, hookBinary: bin)
        let twice = AntigravityHooksPatcher.install(into: once, hookBinary: bin)
        #expect(equal(once, twice))
    }

    @Test func staleBinaryPathIsReplaced() throws {
        let old = "/old/place/xeneon-ai-dashboard-hook"
        let stale = AntigravityHooksPatcher.install(into: foreign, hookBinary: old)
        let patched = AntigravityHooksPatcher.install(into: stale, hookBinary: bin)
        #expect(equal(patched, AntigravityHooksPatcher.install(into: foreign, hookBinary: bin)))
        #expect(!String(decoding: try JSONSerialization.data(withJSONObject: patched), as: UTF8.self).contains("/old/place"))
    }

    @Test func staleShapeIsReplacedWhole() {
        let stale: [String: Any] = ["xeneon-ai-dashboard": ["enabled": false, "Stop": "junk", "Extra": [1]]]
        let patched = AntigravityHooksPatcher.install(into: stale, hookBinary: bin)
        #expect(equal(patched, AntigravityHooksPatcher.install(into: [:], hookBinary: bin)))
    }

    @Test func foreignEntriesAreUntouched() {
        // A foreign key is never ours, even when its commands mention xeneon-ai-dashboard-hook.
        var config = foreign
        config["other"] = ["Stop": [["type": "command", "command": guarded("/x/xeneon-ai-dashboard-hook", "Stop")]]]
        let installed = AntigravityHooksPatcher.install(into: config, hookBinary: bin)
        #expect(equal(installed["my-lint"], config["my-lint"]))
        #expect(equal(installed["other"], config["other"]))
        let removed = AntigravityHooksPatcher.uninstall(from: installed)
        #expect(equal(removed, config))
    }

    @Test func uninstallRemovesOnlyOurKeyAndEmptyMeansDeleteTheFile() {
        let installed = AntigravityHooksPatcher.install(into: [:], hookBinary: bin)
        let removed = AntigravityHooksPatcher.uninstall(from: installed)
        #expect(removed.isEmpty)
        #expect(AntigravityHooksPatcher.isEmpty(removed))
        #expect(!AntigravityHooksPatcher.isEmpty(foreign))
        #expect(equal(AntigravityHooksPatcher.uninstall(from: foreign), foreign))
    }

    @Test func nonObjectEntryIsInvalid() {
        #expect(AntigravityHooksPatcher.hasInvalidEntry(["xeneon-ai-dashboard": [1, 2]]))
        #expect(AntigravityHooksPatcher.hasInvalidEntry(["xeneon-ai-dashboard": "x"]))
        #expect(!AntigravityHooksPatcher.hasInvalidEntry(["xeneon-ai-dashboard": [String: Any]()]))
        #expect(!AntigravityHooksPatcher.hasInvalidEntry(foreign))
    }
}
