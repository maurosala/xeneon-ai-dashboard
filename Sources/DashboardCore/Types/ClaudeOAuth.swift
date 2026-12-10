import Foundation

/// The Claude Code Keychain item as read for a renewal: its JSON (kept only to merge the renewed tokens into), the
/// credential the usage poll uses and the refresh token. Secret: `description` and reflection show only the expiry.
public struct ClaudeCredentialItem: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let json: Data
    public let credential: ClaudeCredential
    let refreshToken: String?

    init(json: Data, credential: ClaudeCredential, refreshToken: String?) {
        self.json = json
        self.credential = credential
        self.refreshToken = refreshToken
    }

    public var description: String { "ClaudeCredentialItem(expiresAt: \(credential.expiresAt))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["expiresAt": credential.expiresAt]) }
}

/// A successful answer of the token endpoint. Secret: `description` and reflection show only `expiresIn`.
public struct OAuthTokenGrant: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable {
    let accessToken: String
    /// Seconds the new access token is valid.
    let expiresIn: TimeInterval
    /// The new refresh token; `nil` when the answer has none (the old one stays).
    let refreshToken: String?

    init(accessToken: String, expiresIn: TimeInterval, refreshToken: String?) {
        self.accessToken = accessToken
        self.expiresIn = expiresIn
        self.refreshToken = refreshToken
    }

    public var description: String { "OAuthTokenGrant(expiresIn: \(expiresIn))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["expiresIn": expiresIn]) }
}

/// One run of `/usr/bin/security` for the Keychain write (`ClaudeCredentialWriter`). It may carry the credential:
/// `description` and reflection show only which kind of run it is.
public enum KeychainCommand: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable {
    /// `/bin/sh -c command`, with `stdin` written to it.
    case shell(String, stdin: Data)
    /// `executable` run directly with `arguments`: no shell, an empty environment.
    case direct(executable: String, arguments: [String])

    public var description: String {
        switch self {
        case .shell: "KeychainCommand.shell"
        case .direct: "KeychainCommand.direct"
        }
    }

    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["kind": description]) }
}

/// Where a renewed credential will be written, settled before the POST (`ClaudeCredentialWriter.prepare`): the
/// item's own account, read from its attributes. No secret.
public struct KeychainWriteTarget: Sendable, Equatable {
    public let account: String

    public init(account: String) {
        self.account = account
    }
}

/// One POST to the token endpoint. Failures carry no body and no token.
public enum OAuthRefreshOutcome: Sendable, Equatable {
    case granted(OAuthTokenGrant)
    /// The refresh token (or the client) was refused: only logging in again helps.
    case rejected
    /// The network, a 429 or a 5xx: try again later.
    case offline
    /// Anything else: another status, a body or a host not understood.
    case failed(status: Int?)
}

/// What one renewal attempt (`ClaudeTokenRenewer`) ended with.
public enum TokenRenewalOutcome: Sendable, Equatable {
    /// A credential that does not need renewing: written and read back, or already renewed by someone else.
    case renewed(ClaudeCredential)
    /// A grant arrived but could not be saved (the write was not sent, did not take, or could not be read back): the
    /// new token is used from memory for this session, and the next renewal sends the in-memory refresh token.
    case renewedUnsaved(ClaudeCredential)
    /// Found before the POST: the item could not be written back (no safe account, or too big for both transports).
    /// Nothing was sent: the refresh token is not spent.
    case cannotSave
    case rejected
    case offline
    case failed
}

/// A renewed credential the Keychain does not hold (`ClaudeTokenRenewer`, C1): kept only in memory, never printed.
struct UnsavedGrant: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// The item's credential when the grant arrived: an item that no longer has it changed meanwhile.
    let base: ClaudeCredential
    let credential: ClaudeCredential
    /// The refresh token to send next instead of the item's spent one.
    let refreshToken: String?

    var description: String { "UnsavedGrant" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}
