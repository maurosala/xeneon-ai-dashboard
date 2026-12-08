import Foundation

/// Reads Claude Code's OAuth credential from the macOS Keychain through `/usr/bin/security`.
/// Only `accessToken` and `expiresAt` are read; the refresh token is never touched. Never throws: nil when the
/// entry is missing, the output is not the expected JSON, or the access is denied.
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
                               killGrace: ClaudeIntegrationKeys.statusLineKillGrace)
    }

    public func read() -> ClaudeCredential? {
        guard let root = try? JSONSerialization.jsonObject(with: run()) as? [String: Any],
              let oauth = root[K.oauthKey] as? [String: Any],
              let token = oauth[K.accessToken] as? String, !token.isEmpty,
              let expiresMs = oauth[K.expiresAt] as? NSNumber, CFGetTypeID(expiresMs) != CFBooleanGetTypeID()
        else { return nil }
        return ClaudeCredential(accessToken: token,
                                expiresAt: Date(timeIntervalSince1970: expiresMs.doubleValue / AppConstants.millisecondsPerSecond))
    }
}
