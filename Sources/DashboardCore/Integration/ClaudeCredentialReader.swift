import Foundation

/// Reads Claude Code's OAuth credential from the macOS Keychain through `/usr/bin/security`.
/// `read()` gives the access token and its expiry, for the usage poll; `readItem()` also keeps the item's JSON and
/// the refresh token, only for a renewal (`ClaudeTokenRenewer`), which needs them in memory to merge and send. Never
/// throws: nil when the entry is missing, the output is not the expected JSON, or the access is denied.
public struct ClaudeCredentialReader: Sendable {
    private typealias K = AnthropicUsageKeys
    private let run: @Sendable () -> Data

    /// `run` returns the stdout of the credential command; tests inject a fake so the real Keychain is never read.
    public init(run: @escaping @Sendable () -> Data = ClaudeCredentialReader.securityCommand) {
        self.run = run
    }

    public static let securityCommand: @Sendable () -> Data = {
        ShellCommandRunner.run(AnthropicUsageKeys.securityCommand, stdin: Data(), environment: [:],
                               timeout: AppConstants.credentialReadTimeout,
                               killGrace: AppConstants.credentialReadKillGrace)
    }

    public func read() -> ClaudeCredential? {
        readItem()?.credential
    }

    public func readItem() -> ClaudeCredentialItem? {
        let json = run()
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let oauth = root[K.oauthKey] as? [String: Any],
              let token = oauth[K.accessToken] as? String, !token.isEmpty,
              let expiresMs = oauth[K.expiresAt] as? NSNumber, CFGetTypeID(expiresMs) != CFBooleanGetTypeID()
        else { return nil }
        let credential = ClaudeCredential(
            accessToken: token, expiresAt: Date(timeIntervalSince1970: expiresMs.doubleValue / AppConstants.millisecondsPerSecond)
        )
        let refreshToken = (oauth[K.refreshToken] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return ClaudeCredentialItem(json: json, credential: credential, refreshToken: refreshToken)
    }
}
