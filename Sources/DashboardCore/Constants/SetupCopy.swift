/// Arguments and texts of `xeneon-ai-dashboard-hook setup` / `teardown` (English).
public enum SetupCopy {
    // Subcommands and options
    public static let setupSubcommand = "setup"
    public static let teardownSubcommand = "teardown"
    public static let onlyOption = "--only"
    public static let dryRunOption = "--dry-run"
    public static let yesOption = "--yes"
    /// The source installer's dry run reads with the build binary and previews the future installed path.
    public static let previewHookPathKey = "XENEON_AI_DASHBOARD_PREVIEW_HOOK_PATH"

    /// Answers that confirm a prompt, compared after trimming and lowercasing; anything else (or no input) skips.
    public static let acceptedAnswers: Set<String> = ["y", "yes"]

    public static let usage = "usage: xeneon-ai-dashboard-hook setup|teardown [--only claude|codex|antigravity] [--dry-run] [--yes]"
    public static let codexFollowUp = "Codex: open Codex and run /hooks to approve the new hooks."
    public static let antigravityFollowUp = "Antigravity: the hooks apply to new conversations."
    /// Printed before the diff of a file whose formatting the write changes (spacing, indent, key order).
    public static let reformatNote = "Note: the file will be reformatted."
    public static let binaryUnknown = "cannot determine the xeneon-ai-dashboard-hook path"

    public static func name(of target: Provider) -> String {
        switch target {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }

    /// Printed after a successful setup write; nil when the agent needs none.
    public static func followUp(after target: Provider) -> String? {
        switch target {
        case .claude: nil
        case .codex: codexFollowUp
        case .antigravity: antigravityFollowUp
        }
    }

    public static func prompt(path: String) -> String { "Apply to \(path)? [y/N] " }
    public static func alreadyConfigured(_ target: Provider) -> String { "\(name(of: target)): already configured" }
    public static func nothingToRemove(_ target: Provider) -> String { "\(name(of: target)): nothing to remove" }
    public static func applied(_ target: Provider, path: String) -> String { "\(name(of: target)): wrote \(path)" }
    public static func removed(_ target: Provider, path: String) -> String { "\(name(of: target)): removed \(path)" }
    public static func skipped(_ target: Provider) -> String { "\(name(of: target)): skipped, no changes" }
    public static func failed(_ target: Provider, reason: String) -> String { "\(name(of: target)): error: \(reason)" }
}
