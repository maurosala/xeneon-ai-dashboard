import Foundation
import Testing
@testable import DashboardCore

struct ClaudeSettingsPatcherTests {
    private let bin = "/Users/example/Applications/EdgeDashboard.app/Contents/Resources/bin/edge-dashboard-hook"
    private let events = ["UserPromptSubmit", "PreToolUse", "Notification", "Stop", "SessionStart", "SessionEnd"]

    private let foreignPreToolUse: [String: Any] = [
        "matcher": "Bash",
        "hooks": [["type": "command", "command": "/usr/local/bin/guard.sh", "timeout": 10]],
    ]
    private let originalStatusLine: [String: Any] = ["type": "command", "command": "~/.claude/statusline.sh", "padding": 0]

    private var initial: [String: Any] {
        [
            "model": "opus",
            "permissions": ["allow": ["Bash(ls:*)"]],
            "hooks": ["PreToolUse": [foreignPreToolUse]],
            "statusLine": originalStatusLine,
        ]
    }

    private func equal(_ a: Any?, _ b: Any?) -> Bool {
        guard let a = a as? NSObject, let b = b as? NSObject else { return a == nil && b == nil }
        return a.isEqual(b)
    }

    private func commands(_ settings: [String: Any], _ event: String) -> [String] {
        let groups = (settings["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }

    @Test func installAddsHooksWithoutTouchingExisting() throws {
        let patched = ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)
        for event in events {
            #expect(commands(patched, event).contains("'\(bin)' hook \(event)"), "\(event)")
        }
        let preToolUse = try #require((patched["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])
        #expect(preToolUse.count == 2)
        #expect(equal(preToolUse[0], foreignPreToolUse))
        let ours = try #require(preToolUse[1]["hooks"] as? [[String: Any]])
        #expect(equal(ours, [["type": "command", "command": "'\(bin)' hook PreToolUse", "timeout": 5]]))
        #expect(equal(patched["model"], "opus"))
        #expect(equal(patched["permissions"], initial["permissions"]))
        let statusLine = try #require(patched["statusLine"] as? [String: Any])
        #expect(statusLine["type"] as? String == "command")
        #expect(statusLine["command"] as? String == "'\(bin)' statusline")
        #expect(statusLine["padding"] as? Int == 0)
        #expect(ClaudeSettingsPatcher.isWrapperStatusLine(patched["statusLine"]))
        #expect(!ClaudeSettingsPatcher.isWrapperStatusLine(initial["statusLine"]))
    }

    @Test func installIsIdempotent() {
        let once = ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)
        let twice = ClaudeSettingsPatcher.install(into: once, hookBinary: bin)
        #expect(equal(once, twice))
    }

    @Test func uninstallRestoresOriginal() {
        let patched = ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)
        let restored = ClaudeSettingsPatcher.uninstall(from: patched, originalStatusLine: originalStatusLine)
        #expect(equal(restored, initial))
    }

    @Test func uninstallWithoutOriginalStatusLineRemovesKeyAndEmptyHooks() {
        let bare: [String: Any] = ["model": "opus"]
        let patched = ClaudeSettingsPatcher.install(into: bare, hookBinary: bin)
        #expect(patched["statusLine"] != nil)
        let restored = ClaudeSettingsPatcher.uninstall(from: patched, originalStatusLine: nil)
        #expect(equal(restored, bare))
    }

    @Test func uninstallLeavesForeignStatusLineAndHooksAlone() {
        var patched = ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)
        let userChoice: [String: Any] = ["type": "command", "command": "echo mine"]
        patched["statusLine"] = userChoice
        let restored = ClaudeSettingsPatcher.uninstall(from: patched, originalStatusLine: originalStatusLine)
        #expect(equal(restored["statusLine"], userChoice))
        #expect(commands(restored, "PreToolUse") == ["/usr/local/bin/guard.sh"])
    }

    @Test func uninstallKeepsForeignEntriesSharingAGroup() {
        let mixed: [String: Any] = ["hooks": ["Stop": [[
            "hooks": [
                ["type": "command", "command": "say done"],
                ["type": "command", "command": "'\(bin)' hook Stop", "timeout": 5],
            ],
        ]]]]
        let restored = ClaudeSettingsPatcher.uninstall(from: mixed, originalStatusLine: nil)
        #expect(commands(restored, "Stop") == ["say done"])
    }

    @Test func quotesBinaryPathForTheShell() {
        let odd = "/tmp/it's here/edge-dashboard-hook"
        let patched = ClaudeSettingsPatcher.install(into: [:], hookBinary: odd)
        #expect(commands(patched, "Stop") == [#"'/tmp/it'\''s here/edge-dashboard-hook' hook Stop"#])
    }

    // MARK: path-independent recognition (fix C1)

    private let otherBin = "/Users/example/old place/edge-dashboard-hook"

    @Test func recognisesDashboardCommandsRegardlessOfPath() {
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' statusline"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(otherBin)' hook Stop"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("/opt/bin/edge-dashboard-hook statusline"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(#""/a b/edge-dashboard-hook" hook PreToolUse"#))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(#"/a\ b/edge-dashboard-hook  statusline"#))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' hook claude Stop"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(otherBin)' hook codex PermissionRequest"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' install"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' setup --only codex"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)'"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("/usr/local/bin/my-edge-dashboard-hook statusline"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("echo edge-dashboard-hook statusline"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("~/.claude/statusline.sh"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(""))
    }

    @Test func installFromAnotherPathReplacesStaleEntriesAndKeepsWrapperPadding() throws {
        let fromA = ClaudeSettingsPatcher.install(into: initial, hookBinary: otherBin)
        let fromB = ClaudeSettingsPatcher.install(into: fromA, hookBinary: bin)
        for event in events {
            let ours = commands(fromB, event).filter(ClaudeSettingsPatcher.isDashboardCommand)
            #expect(ours == ["'\(bin)' hook \(event)"], "\(event)")
        }
        #expect(commands(fromB, "PreToolUse").first == "/usr/local/bin/guard.sh")
        let statusLine = try #require(fromB["statusLine"] as? [String: Any])
        #expect(statusLine["command"] as? String == "'\(bin)' statusline")
        #expect(statusLine["padding"] as? Int == 0)
        #expect(equal(fromB, ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)))
    }

    @Test func uninstallRemovesEntriesInstalledFromAnyPath() {
        let fromA = ClaudeSettingsPatcher.install(into: initial, hookBinary: otherBin)
        let restored = ClaudeSettingsPatcher.uninstall(from: fromA, originalStatusLine: originalStatusLine)
        #expect(equal(restored, initial))
    }

    @Test func uninstallNeverRestoresAWrapperAsOriginal() {
        let patched = ClaudeSettingsPatcher.install(into: ["model": "opus"], hookBinary: bin)
        let staleOriginal: [String: Any] = ["type": "command", "command": "'\(otherBin)' statusline"]
        let restored = ClaudeSettingsPatcher.uninstall(from: patched, originalStatusLine: staleOriginal)
        #expect(restored["statusLine"] == nil)
    }
}
