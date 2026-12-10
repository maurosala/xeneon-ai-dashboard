import Foundation

/// Fixed values of Claude Code's OAuth token renewal (verified in the Claude Code 2.1.339 binary) and of writing the
/// renewed credential back to its Keychain item the way Claude Code does.
public enum ClaudeOAuthKeys {
    // Token endpoint (POST only, platform.claude.com only)
    public static let tokenHost = "platform.claude.com"
    public static let tokenURL = "https://\(tokenHost)/v1/oauth/token"
    public static let httpMethod = "POST"
    public static let httpsScheme = "https"
    public static let contentTypeHeader = "Content-Type"
    public static let jsonContentType = "application/json"
    /// Claude Code's public OAuth client id.
    public static let clientId = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"

    // Request body
    static let grantTypeKey = "grant_type"
    static let refreshTokenGrant = "refresh_token"
    static let refreshTokenKey = "refresh_token"
    static let clientIdKey = "client_id"

    // Response body
    static let accessTokenKey = "access_token"
    static let expiresInKey = "expires_in"
    static let errorKey = "error"
    static let statusOK = 200
    static let statusBadRequest = 400
    static let statusUnauthorized = 401
    static let statusTooManyRequests = 429
    static let serverErrorStatuses = 500...599
    /// OAuth errors of a 400 that mean the refresh token (or the client) is refused: log in again.
    static let rejectionErrors: Set<String> = ["invalid_grant", "invalid_client", "unauthorized_client"]

    // Keychain write through `security -i` (the secret goes on stdin, never in argv or the environment)
    /// The item's attributes, without its secret (no `-w`): only the account is read from them.
    static let attributesCommand =
        "\(AnthropicUsageKeys.securityExecutable) find-generic-password -s \"\(AnthropicUsageKeys.keychainService)\""
    static let interactiveCommand = "\(AnthropicUsageKeys.securityExecutable) -i"
    /// The write as direct argv, for an item whose line `security -i` would split (Claude Code 2.1.339 does the same:
    /// "using argv"): `security add-generic-password -U -a <acct> -s <service> -X <hex>`.
    static func addArguments(account: String, hex: String) -> [String] {
        ["add-generic-password", "-U", "-a", account, "-s", AnthropicUsageKeys.keychainService, "-X", hex]
    }
    /// Longest hex argument sent as argv: far under the system's 1 MiB `ARG_MAX` (the real item is about 10.8 KB).
    static let argvHexLimit = 128 * 1024
    /// Bytes the item may grow by when the new tokens replace the old ones: the preparation (before the POST) checks
    /// the current size plus this, so a grant is never asked for an item that then could not be written.
    static let tokenGrowthAllowance = 4 * 1024
    /// The attribute line of the account: `"acct"<blob>="<account>"`.
    static let accountAttributePrefix = "\"acct\"<blob>="
    static let quote: Character = "\""
    /// What `security -i` reads as one command: a longer line is cut and run in pieces (measured: 4096 bytes with the
    /// newline run whole, 4097 split), so a longer write line is never sent.
    static let interactiveLineLimit = 4096
    /// Characters an account may hold to go between double quotes unescaped: printable ASCII but `"` and `\`.
    static let accountCharacters = Set((0x20...0x7E).filter { $0 != 0x22 && $0 != 0x5C })
    static func addLine(account: String, hex: String) -> String {
        "add-generic-password -U -a \"\(account)\" -s \"\(AnthropicUsageKeys.keychainService)\" -X \"\(hex)\"\n"
    }
    static let hexDigits = Array("0123456789abcdef")
}
