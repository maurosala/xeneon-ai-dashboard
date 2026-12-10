import Foundation

/// The command lines we write into Claude Code's `settings.json`, Codex's and Antigravity's `hooks.json`, and their
/// recognition.
///
/// Written guarded, `[ -x '<bin>' ] || exit 0; exec '<bin>' <arguments>`: once the binary is gone (`brew uninstall`
/// without `teardown`) the hook or status line is a silent success; otherwise `exec` hands stdin, stdout, stderr and
/// the exit status to the binary unchanged. Older versions wrote `'<bin>' <arguments>` unguarded: both forms are ours.
/// Antigravity's commands carry a missing-binary line (Ruling F-1): `[ -x '<bin>' ] || { printf '%s\n' '<line>';
/// exit 0; }; exec '<bin>' <arguments>`, so a gone binary still answers what the relay would have answered.
enum DashboardCommandLine {
    private typealias K = ClaudeIntegrationKeys
    private static let subcommands: Set<String> = [K.hookSubcommand, K.statusLineSubcommand]
    private static let openingWords = ShellSyntax.leadingWords(of: K.commandGuardOpening, count: .max)
    /// The only missing-binary lines we write; a guard printing anything else is not ours.
    private static let missingBinaryLines = Set(AntigravityHookEvent.allCases.map(\.responseLine)).sorted()
    /// Every guard closing we write, as words: the silent one, then one per missing-binary line.
    private static let closings: [[String]] = ([nil] + missingBinaryLines.map(Optional.some)).map {
        ShellSyntax.leadingWords(of: closing(printing: $0), count: .max)
    }
    /// `<bin> <subcommand>`: enough to tell our invocations apart.
    private static let invocationWordCount = 2
    /// Opening, the guarded binary, the longest closing, the invocation.
    private static let maximumWordCount =
        openingWords.count + 1 + (closings.map(\.count).max() ?? 0) + invocationWordCount

    /// `missingBinaryLine`: printed, with a newline, when the binary is gone; nil (Claude, Codex) prints nothing.
    static func guarded(hookBinary: String, arguments: [String], missingBinaryLine: String? = nil) -> String {
        let binary = ShellSyntax.quoted(hookBinary)
        return ([K.commandGuardOpening, binary, closing(printing: missingBinaryLine), binary] + arguments)
            .joined(separator: " ")
    }

    private static func closing(printing line: String?) -> String {
        guard let line else { return K.commandGuardClosing }
        return K.commandGuardLineOpening + " " + ShellSyntax.quoted(line) + K.commandGuardLineClosing
    }

    /// True for `<any path>/xeneon-ai-dashboard-hook hook|statusline …`, guarded (with or without one of our
    /// missing-binary lines) or not, quoted or not. A guard must test the very binary it runs; a command for any other
    /// binary, guarded alike, is never ours, nor is a guard that runs or prints anything else.
    static func isDashboardCommand(_ command: String) -> Bool {
        let words = ShellSyntax.leadingWords(of: command, count: maximumWordCount)
        guard words.starts(with: openingWords) else { return isInvocation(Array(words.prefix(invocationWordCount))) }
        guard words.count > openingWords.count else { return false }
        let testedBinary = words[openingWords.count]
        let afterBinary = words.dropFirst(openingWords.count + 1)
        return closings.contains { closing in
            guard afterBinary.starts(with: closing) else { return false }
            let invocation = Array(afterBinary.dropFirst(closing.count).prefix(invocationWordCount))
            return invocation.first == testedBinary && isInvocation(invocation)
        }
    }

    private static func isInvocation(_ words: [String]) -> Bool {
        guard words.count == invocationWordCount else { return false }
        return URL(fileURLWithPath: words[0]).lastPathComponent == K.executableName && subcommands.contains(words[1])
    }
}
