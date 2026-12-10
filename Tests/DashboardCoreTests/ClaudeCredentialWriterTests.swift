import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Part B: the renewed credential is written back the way Claude Code does it, through a fake runner: the real
/// `security` and the real Keychain are never touched. Fake tokens only.
struct ClaudeCredentialWriterTests {
    /// Records each command (what would be argv, through `/bin/sh -c`) and its stdin; answers the attributes command.
    private final class FakeRunner: Sendable {
        let calls = Mutex<[(command: String, stdin: Data)]>([])
        let attributes: String

        init(account: String) {
            attributes = """
                keychain: "/Users/example/Library/Keychains/login.keychain-db"
                class: "genp"
                attributes:
                    0x00000007 <blob>="Claude Code-credentials"
                    "acct"<blob>=\(account)
                    "svce"<blob>="Claude Code-credentials"

                """
        }

        func run(_ command: String, _ stdin: Data) -> Data {
            calls.withLock { $0.append((command, stdin)) }
            return command.hasSuffix(" -i") ? Data() : Data(attributes.utf8)
        }
    }

    private static let json = Data(#"{"claudeAiOauth":{"accessToken":"fake-access-secret","refreshToken":"fake-refresh-secret","expiresAt":1796923800000}}"#.utf8)

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    @Test func writesWithSecurityInteractiveOnStdinLikeClaudeCode() throws {
        let runner = FakeRunner(account: #""example""#)
        let writer = ClaudeCredentialWriter(run: { runner.run($0, $1) })
        #expect(writer.write(Self.json))

        let calls = runner.calls.withLock { $0 }
        #expect(calls.map(\.command) == [
            #"/usr/bin/security find-generic-password -s "Claude Code-credentials""#,
            "/usr/bin/security -i",
        ])
        #expect(calls[0].stdin.isEmpty)
        let line = try #require(String(data: calls[1].stdin, encoding: .utf8))
        #expect(line == #"add-generic-password -U -a "example" -s "Claude Code-credentials" -X "\#(Self.hex(Self.json))""# + "\n")
        // Lowercase hex, as Claude Code writes it (`security` reads either case).
        #expect(line.contains(Self.hex(Self.json).lowercased()))
        // Nothing secret in what would be argv; the secret is only on stdin, hex-encoded.
        for call in calls {
            #expect(!call.command.contains("secret"))
            #expect(!call.command.contains(" -w"))
        }
        #expect(!line.contains("secret"))
    }

    @Test func readsTheItemsAccountNeverAssumesOne() {
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>="mauro""#) == "mauro")
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>="first.last@example.com""#) == "first.last@example.com")
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>=<NULL>"#) == nil)
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>=0x6D61C3A9  "ma\303\251""#) == nil)
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>="a\"b""#) == nil)
        #expect(ClaudeCredentialWriter.account(fromAttributes: #"    "acct"<blob>="""#) == nil)
        #expect(ClaudeCredentialWriter.account(fromAttributes: "no account here") == nil)
    }

    /// No account, or one that cannot go between quotes as is: nothing is written.
    @Test func refusesToWriteWithoutASafeAccount() {
        for account in ["<NULL>", #""a\\b""#, #"0x00  "x""#] {
            let runner = FakeRunner(account: account)
            #expect(!ClaudeCredentialWriter(run: { runner.run($0, $1) }).write(Self.json), "\(account)")
            #expect(runner.calls.withLock { $0.map(\.command) } == [#"/usr/bin/security find-generic-password -s "Claude Code-credentials""#])
        }
    }

    /// `security -i` runs a line longer than 4096 bytes in pieces: such a line is never sent.
    @Test func refusesALineSecurityWouldSplit() throws {
        let runner = FakeRunner(account: #""example""#)
        let writer = ClaudeCredentialWriter(run: { runner.run($0, $1) })
        let overhead = #"add-generic-password -U -a "example" -s "Claude Code-credentials" -X """#.utf8.count + 1
        let fits = Data(repeating: 0x61, count: (ClaudeOAuthKeys.interactiveLineLimit - overhead) / 2)
        #expect(writer.write(fits))
        #expect(try #require(runner.calls.withLock { $0.last?.stdin.count }) <= 4096)
        let tooLong = Data(repeating: 0x61, count: fits.count + 1)
        let before = runner.calls.withLock { $0.count }
        #expect(!writer.write(tooLong))
        #expect(runner.calls.withLock { $0.dropFirst(before).map(\.command) } == [#"/usr/bin/security find-generic-password -s "Claude Code-credentials""#])
    }
}
