import Foundation
import Testing
@testable import DashboardCore

/// File side of `setup` / `teardown`, in a temp dir: plans never write, `apply` checks, backs up once and writes atomically.
@Suite struct AgentIntegrationInstallerTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("agent-installer-\(UUID().uuidString)")
    private let hookBinary = "/opt/edge/xeneon-ai-dashboard-hook"
    private var paths: SourcePaths {
        SourcePaths(
            claudeProjects: root.appendingPathComponent("projects"), codexSessions: root.appendingPathComponent("codex/sessions"),
            dataDir: root.appendingPathComponent("data"), claudeSettings: root.appendingPathComponent("claude/settings.json"),
            codexHooks: root.appendingPathComponent("codex/hooks.json"),
            antigravityHooks: root.appendingPathComponent("gemini/config/hooks.json")
        )
    }
    private var antigravity: AntigravityHooksInstaller { AntigravityHooksInstaller(paths: paths) }
    private let foreignAntigravity = Data(#"{"my-lint":{"PreToolUse":[{"matcher":"run_command","hooks":[{"type":"command","command":"./lint.sh"}]}]}}"#.utf8)
    private var codex: CodexHooksInstaller { CodexHooksInstaller(paths: paths) }
    private var claude: ClaudeIntegrationInstaller { ClaudeIntegrationInstaller(paths: paths) }
    private let foreignHooks = Data(#"{"description":"mine","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#.utf8)

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func object(at url: URL) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? NSDictionary)
    }

    @Test func setupRefusesInvalidHooksJSON() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let invalid = Data("[1,2]".utf8)
        try write(invalid, to: paths.codexHooks)

        #expect(throws: IntegrationError.invalidSettings(path: paths.codexHooks.path)) {
            try codex.planSetup(hookBinary: hookBinary)
        }
        #expect(try Data(contentsOf: paths.codexHooks) == invalid)
    }

    @Test func applyRefusesWhenFileChangedSinceReview() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(foreignHooks, to: paths.codexHooks)
        let change = try #require(try codex.planSetup(hookBinary: hookBinary))
        let edited = Data(#"{"hooks":{}}"#.utf8)
        try edited.write(to: paths.codexHooks)

        #expect(throws: IntegrationError.changedSinceReview(path: paths.codexHooks.path)) { try codex.apply(change) }
        #expect(try Data(contentsOf: paths.codexHooks) == edited)
        #expect(!FileManager.default.fileExists(atPath: paths.codexHooksBackup.path))
    }

    /// A hand-formatted file (`"k": v`, two-space indent, as people and Claude Code write it) with one real change:
    /// the review shows only that change, after the note that the file will be reformatted.
    @Test func reviewOfAHandFormattedFileShowsOnlyTheRealChange() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let hand = """
        {
          "model": "opus",
          "theme": "dark"
        }
        """
        try write(Data(hand.utf8), to: paths.claudeSettings)

        let change = try #require(try claude.planSetup(hookBinary: hookBinary))
        #expect(change.before == hand)
        #expect(change.isReformatted)
        let review = change.review
        #expect(review.hasPrefix(SetupCopy.reformatNote + "\n--- "))
        let changed = review.split(separator: "\n").filter { $0.hasPrefix("-") || $0.hasPrefix("+") }
        #expect(!changed.contains { $0.contains("model") || $0.contains("theme") })
        #expect(changed.contains { $0.contains("hooks") })
    }

    /// The review is computed from the normalized text; `apply` still checks the raw bytes the user reviewed.
    @Test func applyOfAReformattedReviewStillRefusesARawChange() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(Data("{\"model\": \"opus\"}".utf8), to: paths.claudeSettings)
        let change = try #require(try claude.planSetup(hookBinary: hookBinary))
        #expect(change.isReformatted)
        let respaced = Data("{\"model\" : \"opus\"}".utf8)   // same object, other bytes
        try respaced.write(to: paths.claudeSettings)

        #expect(throws: IntegrationError.changedSinceReview(path: paths.claudeSettings.path)) { try claude.apply(change) }
        #expect(try Data(contentsOf: paths.claudeSettings) == respaced)
    }

    /// A file already in our format (written by an earlier setup) gets no note; nor does a deletion or a new file.
    @Test func reviewOfANormalizedFileHasNoNote() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let new = try #require(try codex.planSetup(hookBinary: hookBinary))
        #expect(!new.isReformatted)
        #expect(!new.review.contains(SetupCopy.reformatNote))
        try codex.apply(new)

        try FileManager.default.createDirectory(
            at: paths.claudeSettings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONConfigFile.serialized(["model": "opus"]).write(to: paths.claudeSettings)
        let normalized = try #require(try claude.planSetup(hookBinary: hookBinary))
        #expect(!normalized.isReformatted)
        #expect(!normalized.review.contains(SetupCopy.reformatNote))

        let deletion = try #require(try codex.planTeardown())
        #expect(deletion.after == nil)
        #expect(!deletion.isReformatted)
    }

    @Test func applyRefusesAFileCreatedSinceReview() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let change = try #require(try codex.planSetup(hookBinary: hookBinary))
        #expect(change.before == nil)
        try write(foreignHooks, to: paths.codexHooks)

        #expect(throws: IntegrationError.changedSinceReview(path: paths.codexHooks.path)) { try codex.apply(change) }
        #expect(try Data(contentsOf: paths.codexHooks) == foreignHooks)
    }

    @Test func applyBacksUpOnceAndWritesAtomically() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // hooks.json is a symlink into a dotfiles folder, with private permissions.
        let real = root.appendingPathComponent("dotfiles/hooks.json")
        try write(foreignHooks, to: real)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path)
        try FileManager.default.createDirectory(at: paths.codexHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: paths.codexHooks, withDestinationURL: real)

        let setup = try #require(try codex.planSetup(hookBinary: hookBinary))
        #expect(setup == ConfigChange(target: .codex, path: paths.codexHooks.path, before: String(decoding: foreignHooks, as: UTF8.self),
                                      after: setup.after, backupPath: paths.codexHooksBackup.path, diffBase: setup.diffBase))
        #expect(setup.isReformatted)   // one compact line becomes pretty-printed
        #expect(try Data(contentsOf: real) == foreignHooks)   // planning writes nothing
        try codex.apply(setup)

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: paths.codexHooks.path) == real.path)
        #expect(try String(contentsOf: real, encoding: .utf8) == setup.after)
        let permissions = try FileManager.default.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        #expect(try Data(contentsOf: paths.codexHooksBackup) == foreignHooks)
        #expect(try codex.planSetup(hookBinary: hookBinary) == nil)

        let teardown = try #require(try codex.planTeardown())
        try codex.apply(teardown)
        #expect(try object(at: real) == JSONSerialization.jsonObject(with: foreignHooks) as? NSDictionary)
        #expect(try Data(contentsOf: paths.codexHooksBackup) == foreignHooks)   // the first backup is kept
    }

    @Test func teardownDeletesAHooksFileThatHoldsOnlyOurs() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let setup = try #require(try codex.planSetup(hookBinary: hookBinary))
        try codex.apply(setup)
        #expect(!FileManager.default.fileExists(atPath: paths.codexHooksBackup.path))   // nothing to back up

        let teardown = try #require(try codex.planTeardown())
        #expect(teardown.after == nil)
        try codex.apply(teardown)
        #expect(!FileManager.default.fileExists(atPath: paths.codexHooks.path))
    }

    @Test func teardownEmptiesASymlinkedHooksFileInsteadOfDeletingTheLink() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appendingPathComponent("dotfiles/hooks.json")
        try write(Data("{}".utf8), to: real)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path)
        try FileManager.default.createDirectory(at: paths.codexHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: paths.codexHooks, withDestinationURL: real)
        try codex.apply(try #require(try codex.planSetup(hookBinary: hookBinary)))

        let teardown = try #require(try codex.planTeardown())
        #expect(teardown.after == "{\n\n}\n")   // written through the link, not deleted
        #expect(!ConfigDiff.unified(before: teardown.before, after: teardown.after, path: teardown.path).contains("/dev/null"))
        try codex.apply(teardown)

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: paths.codexHooks.path) == real.path)
        #expect(try object(at: real) == [:] as NSDictionary)
        #expect(!(try String(contentsOf: real, encoding: .utf8)).contains("xeneon-ai-dashboard-hook"))
        let permissions = try FileManager.default.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        #expect(try codex.planTeardown() == nil)
    }

    @Test func deletionRefusesAFileReplacedByASymlinkSinceReview() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try codex.apply(try #require(try codex.planSetup(hookBinary: hookBinary)))
        let teardown = try #require(try codex.planTeardown())
        #expect(teardown.after == nil)
        // Same bytes, but now behind a link: deleting would drop the link and leave the target's hooks.
        let real = root.appendingPathComponent("dotfiles/hooks.json")
        try write(try Data(contentsOf: paths.codexHooks), to: real)
        try FileManager.default.removeItem(at: paths.codexHooks)
        try FileManager.default.createSymbolicLink(at: paths.codexHooks, withDestinationURL: real)

        #expect(throws: IntegrationError.changedSinceReview(path: paths.codexHooks.path)) { try codex.apply(teardown) }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: paths.codexHooks.path) == real.path)
    }

    @Test func teardownOfMissingFileIsNoChange() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try codex.planTeardown() == nil)
        #expect(try claude.planTeardown() == nil)
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test func claudeSetupThenTeardownRestoresSettingsAndStatusLine() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let original: [String: Any] = ["model": "opus", "statusLine": ["type": "command", "command": "~/.claude/statusline.sh"]]
        let originalBytes = try JSONSerialization.data(withJSONObject: original)
        try write(originalBytes, to: paths.claudeSettings)

        let setup = try #require(try claude.planSetup(hookBinary: hookBinary))
        #expect(!FileManager.default.fileExists(atPath: paths.originalStatusLine.path))   // planning writes nothing
        try claude.apply(setup)
        #expect(try object(at: paths.originalStatusLine) == original["statusLine"] as? NSDictionary)
        #expect(try Data(contentsOf: paths.claudeSettingsBackup) == originalBytes)
        #expect(try claude.planSetup(hookBinary: hookBinary) == nil)

        let teardown = try #require(try claude.planTeardown())
        try claude.apply(teardown)
        #expect(try object(at: paths.claudeSettings) == original as NSDictionary)
        #expect(!FileManager.default.fileExists(atPath: paths.originalStatusLine.path))
        #expect(try claude.planTeardown() == nil)
    }

    // MARK: Antigravity

    @Test func antigravitySetupRefusesNonObjectRootOrEntryUnchanged() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for invalid in [Data("[1]".utf8), Data(#"{"xeneon-ai-dashboard":[1]}"#.utf8), Data("{ nope".utf8)] {
            try write(invalid, to: paths.antigravityHooks)
            #expect(throws: IntegrationError.invalidSettings(path: paths.antigravityHooks.path)) {
                try antigravity.planSetup(hookBinary: hookBinary)
            }
            #expect(throws: IntegrationError.invalidSettings(path: paths.antigravityHooks.path)) { try antigravity.planTeardown() }
            #expect(try Data(contentsOf: paths.antigravityHooks) == invalid)
        }
    }

    @Test func antigravityPlansNeverCreateTheConfigDirectory() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let setup = try #require(try antigravity.planSetup(hookBinary: hookBinary))
        #expect(setup.before == nil && setup.target == .antigravity)
        #expect(try antigravity.planTeardown() == nil)
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test func antigravityApplyKeepsForeignEntriesAndTeardownRestoresThem() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(foreignAntigravity, to: paths.antigravityHooks)
        let setup = try #require(try antigravity.planSetup(hookBinary: hookBinary))
        try antigravity.apply(setup)
        let written = try object(at: paths.antigravityHooks)
        #expect(written["my-lint"] != nil && written["xeneon-ai-dashboard"] != nil)
        #expect(try Data(contentsOf: paths.antigravityHooksBackup) == foreignAntigravity)
        #expect(try antigravity.planSetup(hookBinary: hookBinary) == nil)

        try antigravity.apply(try #require(try antigravity.planTeardown()))
        #expect(try object(at: paths.antigravityHooks) == JSONSerialization.jsonObject(with: foreignAntigravity) as? NSDictionary)
        #expect(try antigravity.planTeardown() == nil)
    }

    @Test func antigravityTeardownDeletesAFileHoldingOnlyOursButKeepsASymlink() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try antigravity.apply(try #require(try antigravity.planSetup(hookBinary: hookBinary)))
        let deletion = try #require(try antigravity.planTeardown())
        #expect(deletion.after == nil)
        try antigravity.apply(deletion)
        #expect(!FileManager.default.fileExists(atPath: paths.antigravityHooks.path))

        let real = root.appendingPathComponent("dotfiles/hooks.json")
        try write(Data("{}".utf8), to: real)
        try FileManager.default.createDirectory(at: paths.antigravityHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: paths.antigravityHooks, withDestinationURL: real)
        try antigravity.apply(try #require(try antigravity.planSetup(hookBinary: hookBinary)))
        let teardown = try #require(try antigravity.planTeardown())
        #expect(teardown.after != nil)
        try antigravity.apply(teardown)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: paths.antigravityHooks.path) == real.path)
        #expect(try object(at: real) == [:] as NSDictionary)
    }
}
