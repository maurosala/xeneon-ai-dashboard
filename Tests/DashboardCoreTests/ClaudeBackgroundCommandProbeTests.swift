import Foundation
import Testing
@testable import DashboardCore

/// A Bash tool command still running under a Claude session: a direct child of the session process whose arguments
/// carry the shell-snapshot marker. Claude Code's own git watcher and other children do not count.
struct ClaudeBackgroundCommandProbeTests {
    private let bashToolArguments = [
        "/bin/zsh", "-c", "source /Users/me/.claude/shell-snapshots/snapshot-zsh-1-x.sh 2>/dev/null || true && eval 'x'",
    ]
    private let gitWatcherArguments = [
        "/bin/sh", "-c", "exec 3<&0; \"$@\" & watcher=$!; wait $watcher", "sh", "/usr/bin/git", "status",
    ]

    @Test func onlyTheShellSnapshotMarkerMakesABashToolCommand() {
        #expect(ClaudeBackgroundCommandProbe.isBashToolCommand(bashToolArguments))
        #expect(!ClaudeBackgroundCommandProbe.isBashToolCommand(gitWatcherArguments))
        #expect(!ClaudeBackgroundCommandProbe.isBashToolCommand(["node", "/opt/mcp/server.js"]))
        #expect(!ClaudeBackgroundCommandProbe.isBashToolCommand([]))
    }

    @Test func aSessionRunsABackgroundCommandWhenAChildIsABashToolCommand() {
        let arguments: [Int32: [String]] = [11: gitWatcherArguments, 12: bashToolArguments]
        let withCommand = ClaudeBackgroundCommandProbe.hasBackgroundCommand(
            pid: 10, children: { $0 == 10 ? [11, 12] : [] }, arguments: { arguments[$0] }
        )
        let watcherOnly = ClaudeBackgroundCommandProbe.hasBackgroundCommand(
            pid: 10, children: { $0 == 10 ? [11] : [] }, arguments: { arguments[$0] }
        )
        let unreadable = ClaudeBackgroundCommandProbe.hasBackgroundCommand(
            pid: 10, children: { _ in [12] }, arguments: { _ in nil }
        )
        #expect(withCommand)
        #expect(!watcherOnly)
        #expect(!unreadable)
    }

    @Test func annotateFillsOnlyEntriesWithAPid() {
        let entries = [
            ClaudeAgentEntry(pid: 10, sessionId: "a"), ClaudeAgentEntry(pid: 20, sessionId: "b"),
            ClaudeAgentEntry(sessionId: "c"),
        ]
        let annotated = ClaudeBackgroundCommandProbe.annotate(entries) { $0 == 10 }
        #expect(annotated.map(\.hasBackgroundCommand) == [true, false, false])
    }

    /// The production process reads, on a real child of the test process (a plain `sleep`, never claude).
    @Test func readsARealChildProcessOfThisProcess() throws {
        let marked = Process()
        marked.executableURL = URL(fileURLWithPath: "/bin/sh")
        marked.arguments = ["-c", "sleep 30", "/Users/me/.claude/shell-snapshots/snapshot-test.sh"]
        try marked.run()
        defer { marked.terminate() }

        let children = ClaudeBackgroundCommandProbe.childPIDs(of: getpid())
        #expect(children.contains(marked.processIdentifier))
        let arguments = try #require(ClaudeBackgroundCommandProbe.arguments(of: marked.processIdentifier))
        #expect(arguments.contains("/Users/me/.claude/shell-snapshots/snapshot-test.sh"))
        #expect(ClaudeBackgroundCommandProbe.hasBackgroundCommand(pid: getpid()))
        #expect(ClaudeBackgroundCommandProbe.arguments(of: -1) == nil)
    }
}
