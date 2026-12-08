import DashboardCore
import Foundation

/// `setup` / `teardown [--only claude|codex] [--dry-run] [--yes]`: per agent, in order, plans the change, prints its
/// diff and writes it only after confirmation. A failing agent is reported and the next one still runs; agents
/// already written stay written.
struct SetupCommand {
    enum Action {
        case setup(hookBinary: String)
        case teardown
    }

    struct Options {
        var only: Provider?
        var isDryRun = false
        var isConfirmed = false

        /// `arguments` follow the subcommand. Nil on an unknown option or an `--only` value not in `targets`.
        static func parse(_ arguments: [String], targets: [Provider]) -> Options? {
            var options = Options()
            var rest = arguments[...]
            while let argument = rest.popFirst() {
                switch argument {
                case SetupCopy.dryRunOption: options.isDryRun = true
                case SetupCopy.yesOption: options.isConfirmed = true
                case SetupCopy.onlyOption:
                    guard let value = rest.popFirst(), let target = Provider(rawValue: value), targets.contains(target) else { return nil }
                    options.only = target
                default: return nil
                }
            }
            return options
        }
    }

    let action: Action
    let options: Options
    let installers: [any AgentIntegrationInstaller]

    /// `EXIT_SUCCESS`, or `EX_SOFTWARE` when any agent failed.
    func run() -> Int32 {
        var hasFailure = false
        for installer in installers where options.only.map({ $0 == installer.target }) ?? true {
            do {
                try handle(installer)
            } catch {
                hasFailure = true
                Self.write(SetupCopy.failed(installer.target, reason: ErrorText.short(error)), to: .standardError)
            }
        }
        return hasFailure ? EX_SOFTWARE : EXIT_SUCCESS
    }

    private func handle(_ installer: any AgentIntegrationInstaller) throws {
        let target = installer.target
        guard let change = try plan(installer) else {
            Self.say(isSetup ? SetupCopy.alreadyConfigured(target) : SetupCopy.nothingToRemove(target))
            return
        }
        Self.say(ConfigDiff.unified(before: change.before, after: change.after, path: change.path), terminator: "")
        guard !options.isDryRun else { return }
        guard options.isConfirmed || Self.confirm(path: change.path) else {
            Self.say(SetupCopy.skipped(target))
            return
        }
        try installer.apply(change)
        Self.say(change.after == nil ? SetupCopy.removed(target, path: change.path) : SetupCopy.applied(target, path: change.path))
        if isSetup, target == .codex { Self.say(SetupCopy.codexFollowUp) }
    }

    private var isSetup: Bool {
        if case .setup = action { return true }
        return false
    }

    private func plan(_ installer: any AgentIntegrationInstaller) throws -> ConfigChange? {
        switch action {
        case .setup(let hookBinary): try installer.planSetup(hookBinary: hookBinary)
        case .teardown: try installer.planTeardown()
        }
    }

    // MARK: - Terminal

    /// One line from stdin; end of input means no.
    private static func confirm(path: String) -> Bool {
        say(SetupCopy.prompt(path: path), terminator: "")
        guard let answer = readLine() else { return false }
        return SetupCopy.acceptedAnswers.contains(answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func say(_ text: String, terminator: String = "\n") {
        write(text, terminator: terminator, to: .standardOutput)
    }

    private static func write(_ text: String, terminator: String = "\n", to handle: FileHandle) {
        try? handle.write(contentsOf: Data((text + terminator).utf8))
    }
}
