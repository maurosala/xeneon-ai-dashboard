import Foundation
import Testing
@testable import DashboardCore

struct ClaudeSettingsPatcherTests {
    private let bin = "/Users/example/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook"
    private let phaseOneEvents = ["UserPromptSubmit", "PreToolUse", "Notification", "Stop", "SessionStart", "SessionEnd"]
    private let events = [
        "UserPromptSubmit", "PreToolUse", "Notification", "Stop", "SessionStart", "SessionEnd",
        "PermissionRequest", "PostToolUse", "PostToolUseFailure", "StopFailure",
    ]
    private let asyncEvents: Set<String> = [
        "PreToolUse", "Notification", "PermissionRequest", "PostToolUse", "PostToolUseFailure", "StopFailure",
    ]
    private let questionAndPlanMatcher = "AskUserQuestion|ExitPlanMode"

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

    /// The guarded form we write: a no-op once the binary is gone.
    private func guarded(_ binary: String, _ arguments: String) -> String {
        let quoted = ShellSyntax.quoted(binary)
        return "[ -x \(quoted) ] || exit 0; exec \(quoted) \(arguments)"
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
            #expect(commands(patched, event).contains(guarded(bin, "hook \(event)")), "\(event)")
        }
        let preToolUse = try #require((patched["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])
        #expect(preToolUse.count == 2)
        #expect(equal(preToolUse[0], foreignPreToolUse))
        let ours = try #require(preToolUse[1]["hooks"] as? [[String: Any]])
        #expect(equal(ours, [["type": "command", "command": guarded(bin, "hook PreToolUse"), "timeout": 5, "async": true]]))
        #expect(equal(patched["model"], "opus"))
        #expect(equal(patched["permissions"], initial["permissions"]))
        let statusLine = try #require(patched["statusLine"] as? [String: Any])
        #expect(statusLine["type"] as? String == "command")
        #expect(statusLine["command"] as? String == guarded(bin, "statusline"))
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
                ["type": "command", "command": guarded(bin, "hook Stop"), "timeout": 5],
            ],
        ]]]]
        let restored = ClaudeSettingsPatcher.uninstall(from: mixed, originalStatusLine: nil)
        #expect(commands(restored, "Stop") == ["say done"])
    }

    @Test func quotesBinaryPathForTheShell() {
        let odd = "/tmp/it's here/xeneon-ai-dashboard-hook"
        let patched = ClaudeSettingsPatcher.install(into: [:], hookBinary: odd)
        let quoted = #"'/tmp/it'\''s here/xeneon-ai-dashboard-hook'"#
        #expect(commands(patched, "Stop") == ["[ -x \(quoted) ] || exit 0; exec \(quoted) hook Stop"])
    }

    // MARK: phase 4: ten events, async handlers, upgrade in place

    private func groups(_ settings: [String: Any], _ event: String) -> [[String: Any]] {
        (settings["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
    }

    private func handlers(_ settings: [String: Any], _ event: String) -> [[String: Any]] {
        groups(settings, event).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
    }

    /// Mauro's settings before phase 4: six sync groups without matcher, a foreign `Bash` group and the wrapper.
    private var phaseOneSettings: [String: Any] {
        legacyGuardedInstall(into: initial, hookBinary: bin)
    }

    private func legacyGuardedInstall(into settings: [String: Any], hookBinary: String) -> [String: Any] {
        var result = settings
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in phaseOneEvents {
            let entry: [String: Any] = ["type": "command", "command": guarded(hookBinary, "hook \(event)"), "timeout": 5]
            hooks[event] = (hooks[event] as? [Any] ?? []) + [["hooks": [entry]]]
        }
        result["hooks"] = hooks
        result["statusLine"] = ["type": "command", "command": guarded(hookBinary, "statusline"), "padding": 0]
        return result
    }

    @Test func installSubscribesTenEventsWithAsyncAndMatchers() throws {
        let patched = ClaudeSettingsPatcher.install(into: [:], hookBinary: bin)
        #expect(ClaudeHookEvent.allCases.count == 10)
        for event in events {
            let ours = groups(patched, event)
            #expect(ours.count == 1, "\(event)")
            let matcher = ours.first?["matcher"] as? String
            #expect(matcher == (["PostToolUse", "PostToolUseFailure"].contains(event) ? questionAndPlanMatcher : nil), "\(event)")
            let handler = try #require(handlers(patched, event).first)
            #expect(handler["command"] as? String == guarded(bin, "hook \(event)"), "\(event)")
            #expect((handler["async"] as? Bool == true) == asyncEvents.contains(event), "\(event)")
            #expect(handler["timeout"] as? Int == 5, "\(event)")
        }
        #expect(Set((patched["hooks"] as? [String: Any] ?? [:]).keys) == Set(events))
    }

    @Test func handlersCarryNoDecisionOrRewakeKeys() {
        let patched = ClaudeSettingsPatcher.install(into: [:], hookBinary: bin)
        for event in events {
            for handler in handlers(patched, event) {
                #expect(Set(handler.keys).isSubset(of: ["type", "command", "timeout", "async"]), "\(event)")
            }
        }
    }

    @Test func phaseOneInstallUpgradesInPlace() throws {
        let before = phaseOneSettings
        let upgraded = ClaudeSettingsPatcher.install(into: before, hookBinary: bin)
        let preToolUse = groups(upgraded, "PreToolUse")
        #expect(equal(preToolUse.first, foreignPreToolUse))
        #expect(preToolUse.count == 2)
        for event in ["UserPromptSubmit", "Stop", "SessionStart", "SessionEnd"] {
            #expect(equal(groups(upgraded, event), groups(before, event)), "\(event)")
        }
        for event in ["PreToolUse", "Notification"] {
            let ours = handlers(upgraded, event).filter { ClaudeSettingsPatcher.isDashboardCommand($0["command"] as? String ?? "") }
            #expect(ours.count == 1, "\(event)")
            #expect(ours.first?["async"] as? Bool == true, "\(event)")
        }
        for event in ["PermissionRequest", "PostToolUse", "PostToolUseFailure", "StopFailure"] {
            #expect(groups(upgraded, event).count == 1, "\(event)")
        }
        #expect(equal(upgraded, ClaudeSettingsPatcher.install(into: upgraded, hookBinary: bin)))
    }

    @Test func installReplacesAWrongMatcherOrNonAsyncHandlerOfOurs() {
        var settings = ClaudeSettingsPatcher.install(into: [:], hookBinary: bin)
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        hooks["PostToolUse"] = [["hooks": [["type": "command", "command": guarded(bin, "hook PostToolUse"), "timeout": 5]]]]
        settings["hooks"] = hooks
        let repaired = ClaudeSettingsPatcher.install(into: settings, hookBinary: bin)
        #expect(groups(repaired, "PostToolUse").count == 1)
        #expect(groups(repaired, "PostToolUse").first?["matcher"] as? String == questionAndPlanMatcher)
        #expect(handlers(repaired, "PostToolUse").first?["async"] as? Bool == true)
    }

    /// Our old sync handler shares a matcher group with a foreign one: the upgrade replaces only ours (async now) and
    /// keeps the foreign handler, its group and its matcher as they were.
    @Test func upgradeOfAMixedGroupKeepsTheForeignHandler() {
        let foreignHandler: [String: Any] = ["type": "command", "command": "/usr/local/bin/guard.sh", "timeout": 10]
        let mixed: [String: Any] = ["hooks": ["PreToolUse": [[
            "matcher": "Bash",
            "hooks": [foreignHandler, ["type": "command", "command": guarded(bin, "hook PreToolUse"), "timeout": 5]],
        ]]]]

        let upgraded = ClaudeSettingsPatcher.install(into: mixed, hookBinary: bin)

        let all = handlers(upgraded, "PreToolUse")
        let ours = all.filter { ClaudeSettingsPatcher.isDashboardCommand($0["command"] as? String ?? "") }
        #expect(all.filter { equal($0, foreignHandler) }.count == 1)
        #expect(ours.count == 1)
        #expect(ours.first?["async"] as? Bool == true)
        let foreignGroup = groups(upgraded, "PreToolUse").first { group in
            (group["hooks"] as? [[String: Any]] ?? []).contains { equal($0, foreignHandler) }
        }
        #expect(foreignGroup?["matcher"] as? String == "Bash")
        #expect((foreignGroup?["hooks"] as? [Any])?.count == 1)
        #expect(equal(upgraded, ClaudeSettingsPatcher.install(into: upgraded, hookBinary: bin)))
    }

    @Test func staleBinaryPathIsReplacedOnNewEvents() {
        let fromA = ClaudeSettingsPatcher.install(into: phaseOneSettings, hookBinary: otherBin)
        let fromB = ClaudeSettingsPatcher.install(into: fromA, hookBinary: bin)
        for event in ["PermissionRequest", "PostToolUse", "PostToolUseFailure", "StopFailure"] {
            #expect(commands(fromB, event) == [guarded(bin, "hook \(event)")], "\(event)")
        }
    }

    @Test func uninstallRemovesAllTenEventsAndKeepsForeign() {
        let patched = ClaudeSettingsPatcher.install(into: phaseOneSettings, hookBinary: bin)
        let restored = ClaudeSettingsPatcher.uninstall(from: patched, originalStatusLine: originalStatusLine)
        #expect(equal(restored, initial))
        #expect(equal(groups(restored, "PreToolUse"), [foreignPreToolUse]))
    }

    // MARK: path-independent recognition (fix C1)

    private let otherBin = "/Users/example/old place/xeneon-ai-dashboard-hook"

    @Test func recognisesDashboardCommandsRegardlessOfPath() {
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' statusline"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(otherBin)' hook Stop"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("/opt/bin/xeneon-ai-dashboard-hook statusline"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(#""/a b/xeneon-ai-dashboard-hook" hook PreToolUse"#))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(#"/a\ b/xeneon-ai-dashboard-hook  statusline"#))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' hook claude Stop"))
        #expect(ClaudeSettingsPatcher.isDashboardCommand("'\(otherBin)' hook codex PermissionRequest"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' install"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)' setup --only codex"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("'\(bin)'"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("/usr/local/bin/my-xeneon-ai-dashboard-hook statusline"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("echo xeneon-ai-dashboard-hook statusline"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("~/.claude/statusline.sh"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(""))
    }

    @Test func installFromAnotherPathReplacesStaleEntriesAndKeepsWrapperPadding() throws {
        let fromA = ClaudeSettingsPatcher.install(into: initial, hookBinary: otherBin)
        let fromB = ClaudeSettingsPatcher.install(into: fromA, hookBinary: bin)
        for event in events {
            let ours = commands(fromB, event).filter(ClaudeSettingsPatcher.isDashboardCommand)
            #expect(ours == [guarded(bin, "hook \(event)")], "\(event)")
        }
        #expect(commands(fromB, "PreToolUse").first == "/usr/local/bin/guard.sh")
        let statusLine = try #require(fromB["statusLine"] as? [String: Any])
        #expect(statusLine["command"] as? String == guarded(bin, "statusline"))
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

    // MARK: guarded commands (no-ops once the binary is gone) and the legacy unguarded form

    /// The settings an older version left: the same entries, written without the guard.
    private func legacyInstall(into settings: [String: Any], hookBinary: String) -> [String: Any] {
        var result = settings
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in phaseOneEvents {
            let entry: [String: Any] = ["type": "command", "command": "'\(hookBinary)' hook \(event)", "timeout": 5]
            hooks[event] = (hooks[event] as? [Any] ?? []) + [["hooks": [entry]]]
        }
        result["hooks"] = hooks
        result["statusLine"] = ["type": "command", "command": "'\(hookBinary)' statusline", "padding": 0]
        return result
    }

    @Test func recognisesGuardedCommandsRegardlessOfPath() {
        #expect(ClaudeSettingsPatcher.isDashboardCommand(guarded(bin, "statusline")))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(guarded(otherBin, "hook Stop")))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(guarded("/tmp/it's here/xeneon-ai-dashboard-hook", "hook codex Stop")))
        #expect(ClaudeSettingsPatcher.isDashboardCommand(guarded("/opt/bin/xeneon-ai-dashboard-hook", "hook claude PreToolUse")))
    }

    @Test func neverMistakesAForeignGuardedCommandForOurs() {
        let foreign = "/usr/local/bin/other-tool"
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(guarded(foreign, "hook Stop")))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(guarded("/usr/local/bin/my-xeneon-ai-dashboard-hook", "statusline")))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(guarded(bin, "install")))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand(guarded(bin, "")))
        // The guard checks one binary and runs another: not a command we ever write.
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("[ -x '\(bin)' ] || exit 0; exec '\(foreign)' hook Stop"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("[ -x '\(foreign)' ] || exit 0; exec '\(bin)' hook Stop"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("[ -x '\(bin)' ] && say done"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("[ -x '\(bin)' ] || exit 0; echo '\(bin)' hook Stop"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("say done"))
        #expect(!ClaudeSettingsPatcher.isDashboardCommand("[ -x"))
    }

    @Test func installReplacesLegacyUnguardedEntries() throws {
        let legacy = legacyInstall(into: initial, hookBinary: bin)
        let migrated = ClaudeSettingsPatcher.install(into: legacy, hookBinary: bin)
        for event in events {
            let ours = commands(migrated, event).filter(ClaudeSettingsPatcher.isDashboardCommand)
            #expect(ours == [guarded(bin, "hook \(event)")], "\(event)")
        }
        #expect(commands(migrated, "PreToolUse").first == "/usr/local/bin/guard.sh")
        let statusLine = try #require(migrated["statusLine"] as? [String: Any])
        #expect(statusLine["command"] as? String == guarded(bin, "statusline"))
        #expect(equal(migrated, ClaudeSettingsPatcher.install(into: initial, hookBinary: bin)))
    }

    @Test func uninstallRemovesLegacyAndGuardedEntries() {
        let legacy = legacyInstall(into: initial, hookBinary: otherBin)
        let both = ClaudeSettingsPatcher.install(into: legacy, hookBinary: bin)
        #expect(ClaudeSettingsPatcher.isWrapperStatusLine(legacy["statusLine"]))
        #expect(equal(ClaudeSettingsPatcher.uninstall(from: legacy, originalStatusLine: originalStatusLine), initial))
        #expect(equal(ClaudeSettingsPatcher.uninstall(from: both, originalStatusLine: originalStatusLine), initial))
    }

    @Test func uninstallNeverRestoresAGuardedWrapperAsOriginal() {
        let legacy = legacyInstall(into: ["model": "opus"], hookBinary: bin)
        let staleOriginal: [String: Any] = ["type": "command", "command": guarded(otherBin, "statusline")]
        let restored = ClaudeSettingsPatcher.uninstall(from: legacy, originalStatusLine: staleOriginal)
        #expect(restored["statusLine"] == nil)
    }
}
