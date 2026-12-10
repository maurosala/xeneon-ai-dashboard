import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Part B: the renewed credential is written back the way Claude Code does it, through a fake runner: the real
/// `security` and the real Keychain are never touched. Fake tokens only.
struct ClaudeCredentialWriterTests {
    /// Records each command; answers the attributes command with an item of the given account.
    private final class FakeRunner: Sendable {
        let calls = Mutex<[KeychainCommand]>([])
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

        func run(_ command: KeychainCommand) -> Data {
            calls.withLock { $0.append(command) }
            if case .shell(let line, _) = command, line == Self.attributesLine { return Data(attributes.utf8) }
            return Data()
        }

        var all: [KeychainCommand] { calls.withLock { $0 } }

        static let attributesLine = #"/usr/bin/security find-generic-password -s "Claude Code-credentials""#
    }

    private static let attributesCall = KeychainCommand.shell(FakeRunner.attributesLine, stdin: Data())
    private static let small = Data(#"{"claudeAiOauth":{"accessToken":"fake-access-secret","refreshToken":"fake-refresh-secret","expiresAt":1796923800000}}"#.utf8)

    /// Like the real item (5385 bytes, about 5052 of them an `mcpOAuth` key): too long for a `security -i` line.
    private static let big: Data = {
        let mcp = String(repeating: "m", count: 5052)
        return Data(#"{"claudeAiOauth":{"accessToken":"fake-access-secret","refreshToken":"fake-refresh-secret","expiresAt":1796923800000},"mcpOAuth":{"server":"\#(mcp)"}}"#.utf8)
    }()

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    private func writer(_ runner: FakeRunner) -> ClaudeCredentialWriter {
        ClaudeCredentialWriter(run: { runner.run($0) })
    }

    /// What the renewer does: prepare (before any POST), then write with the prepared target.
    private func write(_ json: Data, with runner: FakeRunner) -> Bool {
        let writer = writer(runner)
        guard let target = writer.prepare(itemSize: json.count) else { return false }
        return writer.write(json, to: target)
    }

    /// An item whose line fits goes on `security -i`'s stdin, as Claude Code does it.
    @Test func smallItemGoesOnSecurityInteractiveStdin() throws {
        let runner = FakeRunner(account: #""example""#)
        #expect(write(Self.small, with: runner))
        let line = #"add-generic-password -U -a "example" -s "Claude Code-credentials" -X "\#(Self.hex(Self.small))""# + "\n"
        #expect(runner.all == [Self.attributesCall, .shell("/usr/bin/security -i", stdin: Data(line.utf8))])
        // Lowercase hex, as Claude Code writes it (`security` reads either case); nothing secret in a command line.
        #expect(line.contains(Self.hex(Self.small).lowercased()))
        for call in runner.all {
            guard case .shell(let command, _) = call else { continue }
            #expect(!command.contains("secret") && !command.contains(" -w"))
        }
    }

    /// Round 3: an item whose line `security -i` would split goes as direct argv (no shell, empty environment), as
    /// Claude Code 2.1.339 does ("using argv"); Mauro approved the secret in that one short-lived process's argv.
    @Test func bigItemGoesAsDirectArgv() throws {
        #expect(Self.big.count > ClaudeOAuthKeys.interactiveLineLimit)
        let runner = FakeRunner(account: #""example""#)
        #expect(write(Self.big, with: runner))
        #expect(runner.all == [Self.attributesCall, .direct(
            executable: "/usr/bin/security",
            arguments: ["add-generic-password", "-U", "-a", "example", "-s", "Claude Code-credentials", "-X", Self.hex(Self.big)]
        )])
    }

    /// The choice happens at the line limit: 4096 bytes with the newline on stdin, one byte more as argv.
    @Test func transportSwitchesAtTheInteractiveLineLimit() throws {
        let overhead = #"add-generic-password -U -a "example" -s "Claude Code-credentials" -X """#.utf8.count + 1
        let fits = Data(repeating: 0x61, count: (ClaudeOAuthKeys.interactiveLineLimit - overhead) / 2)
        let runner = FakeRunner(account: #""example""#)
        #expect(write(fits, with: runner))
        guard case .shell(_, let stdin) = try #require(runner.all.last) else { Issue.record("stdin expected"); return }
        #expect(stdin.count == ClaudeOAuthKeys.interactiveLineLimit)

        #expect(write(Data(repeating: 0x61, count: fits.count + 1), with: runner))
        guard case .direct = try #require(runner.all.last) else { Issue.record("argv expected"); return }
    }

    /// C1: the preparation (before any POST) refuses an item neither transport would carry, with room for the new
    /// tokens; a write past the limit is refused too. Nothing is written.
    @Test func refusesAnItemNeitherTransportCarries() throws {
        let runner = FakeRunner(account: #""example""#)
        let limit = ClaudeOAuthKeys.argvHexLimit / 2 - ClaudeOAuthKeys.tokenGrowthAllowance
        #expect(writer(runner).prepare(itemSize: limit) != nil)
        #expect(writer(runner).prepare(itemSize: limit + 1) == nil)
        let target = try #require(writer(runner).prepare(itemSize: Self.small.count))
        let callsBefore = runner.all.count
        #expect(!writer(runner).write(Data(repeating: 0x61, count: ClaudeOAuthKeys.argvHexLimit / 2 + 1), to: target))
        #expect(runner.all.count == callsBefore)
        #expect(runner.all.allSatisfy { $0 == Self.attributesCall })
    }

    /// The write uses the prepared account: the attributes are read once, before the POST.
    @Test func writeUsesThePreparedAccount() throws {
        let runner = FakeRunner(account: #""example""#)
        let target = try #require(writer(runner).prepare(itemSize: Self.small.count))
        #expect(target.account == "example")
        #expect(writer(runner).write(Self.small, to: target))
        #expect(runner.all.filter { $0 == Self.attributesCall }.count == 1)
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

    /// No account, or one that cannot go between quotes as is: nothing is written, by either transport.
    @Test func refusesToWriteWithoutASafeAccount() {
        for account in ["<NULL>", #""a\\b""#, #"0x00  "x""#] {
            for item in [Self.small, Self.big] {
                let runner = FakeRunner(account: account)
                #expect(writer(runner).prepare(itemSize: item.count) == nil, "\(account)")
                #expect(!write(item, with: runner), "\(account)")
                #expect(runner.all == [Self.attributesCall, Self.attributesCall])
            }
        }
    }

    /// The direct run: the arguments reach the program as they are (no shell splits or expands them) and the
    /// environment is empty.
    @Test func directRunUsesNoShellAndAnEmptyEnvironment() {
        let echoed = ShellCommandRunner.run(
            executable: "/bin/echo", arguments: ["a b", "$HOME", "*"], stdin: Data(), environment: [:], timeout: 5, killGrace: 0.2
        )
        #expect(String(decoding: echoed, as: UTF8.self) == "a b $HOME *\n")
        let environment = ShellCommandRunner.run(
            executable: "/usr/bin/env", arguments: [], stdin: Data(), environment: [:], timeout: 5, killGrace: 0.2
        )
        #expect(environment.isEmpty)
    }

    /// A command never prints the item: `description` keeps only its shape.
    @Test func commandDescriptionHidesTheSecret() {
        let command = KeychainCommand.direct(executable: "/usr/bin/security", arguments: ["-X", "fake-secret-hex"])
        let stdin = KeychainCommand.shell("/usr/bin/security -i", stdin: Data("fake-secret-line".utf8))
        var dumped = ""
        dump(command, to: &dumped)
        dump(stdin, to: &dumped)
        for text in ["\(command)", "\(stdin)", String(reflecting: command), dumped] {
            #expect(!text.contains("secret"))
        }
    }
}
