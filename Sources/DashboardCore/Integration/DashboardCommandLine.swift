import Foundation

/// The command lines we write into Claude Code's `settings.json` and Codex's `hooks.json`, and their recognition.
///
/// Written guarded, `[ -x '<bin>' ] || exit 0; exec '<bin>' <arguments>`: once the binary is gone (`brew uninstall`
/// without `teardown`) the hook or status line is a silent success; otherwise `exec` hands stdin, stdout, stderr and
/// the exit status to the binary unchanged. Older versions wrote `'<bin>' <arguments>` unguarded: both forms are ours.
enum DashboardCommandLine {
    private typealias K = ClaudeIntegrationKeys
    private static let subcommands: Set<String> = [K.hookSubcommand, K.statusLineSubcommand]
    private static let openingWords = ShellSyntax.leadingWords(of: K.commandGuardOpening, count: .max)
    private static let closingWords = ShellSyntax.leadingWords(of: K.commandGuardClosing, count: .max)
    /// Opening, the guarded binary, closing: the words before the invocation itself.
    private static let guardWordCount = openingWords.count + 1 + closingWords.count
    /// `<bin> <subcommand>`: enough to tell our invocations apart.
    private static let invocationWordCount = 2

    static func guarded(hookBinary: String, arguments: [String]) -> String {
        let binary = ShellSyntax.quoted(hookBinary)
        return ([K.commandGuardOpening, binary, K.commandGuardClosing, binary] + arguments).joined(separator: " ")
    }

    /// True for `<any path>/edge-dashboard-hook hook|statusline …`, guarded or not, quoted or not. A guard must test
    /// the very binary it runs; a command for any other binary, guarded alike, is never ours.
    static func isDashboardCommand(_ command: String) -> Bool {
        let words = ShellSyntax.leadingWords(of: command, count: guardWordCount + invocationWordCount)
        guard words.starts(with: openingWords) else { return isInvocation(Array(words.prefix(invocationWordCount))) }
        guard words.count == guardWordCount + invocationWordCount else { return false }
        let testedBinary = words[openingWords.count]
        let closing = words[(openingWords.count + 1)..<guardWordCount]
        let invocation = Array(words[guardWordCount...])
        return closing.elementsEqual(closingWords) && invocation.first == testedBinary && isInvocation(invocation)
    }

    private static func isInvocation(_ words: [String]) -> Bool {
        guard words.count == invocationWordCount else { return false }
        return URL(fileURLWithPath: words[0]).lastPathComponent == K.executableName && subcommands.contains(words[1])
    }
}
