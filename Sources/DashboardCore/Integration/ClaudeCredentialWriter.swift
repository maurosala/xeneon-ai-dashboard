import Foundation

/// Writes a renewed credential back to Claude Code's Keychain item exactly as Claude Code does: `security -i`, with
/// the line `add-generic-password -U -a "<acct>" -s "Claude Code-credentials" -X "<hex of the JSON>"` on stdin. The
/// secret never appears in argv or the environment (the runner gets a fixed command and an empty environment), and
/// nothing about it is logged or written to a file.
///
/// - The account is the item's own `acct`, read from its attributes (`find-generic-password` without `-w`: no
///   secret), never assumed. One that is missing, shown in hex or holding `"` or `\` is not written: it could not go
///   between quotes as is.
/// - A line longer than `security -i` runs in one piece (`ClaudeOAuthKeys.interactiveLineLimit`) is never sent.
/// - `write` says whether the line was sent; whether it took is known only by reading the item back
///   (`ClaudeTokenRenewer`).
public struct ClaudeCredentialWriter: Sendable {
    /// Runs a fixed shell command with `stdin`, returns its stdout. Tests inject a fake: the Keychain is never touched.
    public typealias Run = @Sendable (_ command: String, _ stdin: Data) -> Data
    private typealias Keys = ClaudeOAuthKeys

    private let run: Run

    public init(run: @escaping Run = ClaudeCredentialWriter.securityRunner) {
        self.run = run
    }

    public static let securityRunner: Run = { command, stdin in
        ShellCommandRunner.run(command, stdin: stdin, environment: [:], timeout: AppConstants.credentialReadTimeout,
                               killGrace: AppConstants.credentialReadKillGrace)
    }

    public func write(_ json: Data) -> Bool {
        let attributes = String(decoding: run(Keys.attributesCommand, Data()), as: UTF8.self)
        guard let account = Self.account(fromAttributes: attributes) else { return false }
        let line = Data(Keys.addLine(account: account, hex: Self.hex(json)).utf8)
        guard line.count <= Keys.interactiveLineLimit else { return false }
        _ = run(Keys.interactiveCommand, line)
        return true
    }

    /// The account of `"acct"<blob>="<account>"`, when it is a quoted string of safe characters.
    static func account(fromAttributes attributes: String) -> String? {
        guard let line = attributes.split(separator: "\n").first(where: { $0.contains(Keys.accountAttributePrefix) }),
              let range = line.range(of: Keys.accountAttributePrefix) else { return nil }
        let value = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard value.count >= 2, value.first == Keys.quote, value.last == Keys.quote else { return nil }
        let account = String(value.dropFirst().dropLast())
        guard !account.isEmpty,
              account.unicodeScalars.allSatisfy({ Keys.accountCharacters.contains(Int($0.value)) }) else { return nil }
        return account
    }

    private static func hex(_ data: Data) -> String {
        var text = ""
        text.reserveCapacity(data.count * 2)
        for byte in data {
            text.append(Keys.hexDigits[Int(byte >> 4)])
            text.append(Keys.hexDigits[Int(byte & 0x0F)])
        }
        return text
    }
}
