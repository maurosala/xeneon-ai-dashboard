/// Arguments and texts of `edge-dashboard-hook setup` / `teardown` (Italian).
public enum SetupCopy {
    // Subcommands and options
    public static let setupSubcommand = "setup"
    public static let teardownSubcommand = "teardown"
    public static let onlyOption = "--only"
    public static let dryRunOption = "--dry-run"
    public static let yesOption = "--yes"

    /// Answers that confirm a prompt, compared after trimming and lowercasing; anything else (or no input) skips.
    public static let acceptedAnswers: Set<String> = ["s", "si", "sì", "y", "yes"]

    public static let usage = "uso: edge-dashboard-hook setup|teardown [--only claude|codex|antigravity] [--dry-run] [--yes]"
    public static let codexFollowUp = "Codex: apri Codex ed esegui /hooks per approvare i nuovi hook."
    public static let antigravityFollowUp = "Antigravity: gli hook valgono per le conversazioni nuove."
    /// Printed before the diff of a file whose formatting the write changes (spacing, indent, key order).
    public static let reformatNote = "Nota: il file verrà riformattato."
    public static let binaryUnknown = "impossibile determinare il percorso di edge-dashboard-hook"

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

    public static func prompt(path: String) -> String { "Applicare a \(path)? [s/N] " }
    public static func alreadyConfigured(_ target: Provider) -> String { "\(name(of: target)): già configurato" }
    public static func nothingToRemove(_ target: Provider) -> String { "\(name(of: target)): niente da rimuovere" }
    public static func applied(_ target: Provider, path: String) -> String { "\(name(of: target)): scritto \(path)" }
    public static func removed(_ target: Provider, path: String) -> String { "\(name(of: target)): rimosso \(path)" }
    public static func skipped(_ target: Provider) -> String { "\(name(of: target)): saltato, nessuna modifica" }
    public static func failed(_ target: Provider, reason: String) -> String { "\(name(of: target)): errore: \(reason)" }
}
