import Foundation

/// Writes a renewed credential back to Claude Code's Keychain item exactly as Claude Code does.
///
/// - An item whose line fits `security -i` (`ClaudeOAuthKeys.interactiveLineLimit`) goes on its stdin:
///   `add-generic-password -U -a "<acct>" -s "Claude Code-credentials" -X "<hex of the JSON>"`.
/// - A longer item (the real one is about 5.4 KB, most of it `mcpOAuth`) goes as direct argv of
///   `/usr/bin/security add-generic-password -U -a <acct> -s "Claude Code-credentials" -X <hex>`: no shell, an empty
///   environment, stderr discarded, the same 5 s deadline. Mauro approved this (Round 3): the secret is in that one
///   short-lived process's argv, as Claude Code 2.1.339 itself does it ("using argv"). Never in the environment.
/// - Nothing about the write is logged, and nothing is written to a file.
/// - The account is the item's own `acct`, read from its attributes (`find-generic-password` without `-w`: no
///   secret), never assumed. One that is missing, shown in hex or holding `"` or `\` is not written.
/// - An item past `ClaudeOAuthKeys.argvHexLimit` is not written at all.
/// - `prepare` runs before the POST (C1): it reads the account and checks that an item of that size (plus room for
///   the new tokens) goes by one of the two transports; nil means a grant could not be kept, so none is asked for.
/// - `write` says whether a write was sent; whether it took is known only by reading the item back
///   (`ClaudeTokenRenewer`).
public struct ClaudeCredentialWriter: Sendable {
    /// Runs one `security` command, returns its stdout. Tests inject a fake: the Keychain is never touched.
    public typealias Run = @Sendable (KeychainCommand) -> Data
    private typealias Keys = ClaudeOAuthKeys

    private let run: Run

    public init(run: @escaping Run = ClaudeCredentialWriter.securityRunner) {
        self.run = run
    }

    public static let securityRunner: Run = { command in
        switch command {
        case .shell(let line, let stdin):
            ShellCommandRunner.run(line, stdin: stdin, environment: [:], timeout: AppConstants.credentialReadTimeout,
                                   killGrace: AppConstants.credentialReadKillGrace)
        case .direct(let executable, let arguments):
            ShellCommandRunner.run(executable: executable, arguments: arguments, stdin: Data(), environment: [:],
                                   timeout: AppConstants.credentialReadTimeout,
                                   killGrace: AppConstants.credentialReadKillGrace)
        }
    }

    /// The item's account, when an item of `itemSize` bytes grown by `tokenGrowthAllowance` could be written.
    public func prepare(itemSize: Int) -> KeychainWriteTarget? {
        let attributes = String(decoding: run(.shell(Keys.attributesCommand, stdin: Data())), as: UTF8.self)
        guard let account = Self.account(fromAttributes: attributes),
              (itemSize + Keys.tokenGrowthAllowance) * 2 <= Keys.argvHexLimit else { return nil }
        return KeychainWriteTarget(account: account)
    }

    /// Sends the write for `target`'s account; false when neither transport carries `json`.
    public func write(_ json: Data, to target: KeychainWriteTarget) -> Bool {
        guard let command = Self.command(account: target.account, json: json) else { return false }
        _ = run(command)
        return true
    }

    /// The `security -i` stdin line when it fits, else the direct argv when the hex fits; nil when neither does.
    static func command(account: String, json: Data) -> KeychainCommand? {
        let hex = hex(json)
        let line = Data(Keys.addLine(account: account, hex: hex).utf8)
        if line.count <= Keys.interactiveLineLimit { return .shell(Keys.interactiveCommand, stdin: line) }
        guard hex.utf8.count <= Keys.argvHexLimit else { return nil }
        return .direct(executable: AnthropicUsageKeys.securityExecutable, arguments: Keys.addArguments(account: account, hex: hex))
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
