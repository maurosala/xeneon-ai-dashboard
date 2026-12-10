import Foundation

/// Fixed values for reading Claude limits from Anthropic's usage endpoint and Claude Code's Keychain credential.
public enum AnthropicUsageKeys {
    // Endpoint and request headers (GET only, api.anthropic.com only)
    public static let host = "api.anthropic.com"
    public static let usageURL = "https://\(host)/api/oauth/usage"
    public static let httpMethod = "GET"
    public static let authorizationHeader = "Authorization"
    public static let bearerPrefix = "Bearer "
    public static let betaHeader = "anthropic-beta"
    public static let betaValue = "oauth-2025-04-20"
    public static let userAgentHeader = "User-Agent"
    public static let userAgentValue = "xeneon-ai-dashboard"

    // HTTP status codes the usage endpoint is mapped on
    public static let statusOK = 200
    public static let statusUnauthorized = 401
    public static let statusForbidden = 403
    public static let statusTooManyRequests = 429
    public static let serverErrorStatuses = 500...599
    /// Seconds to wait, sent with a 429 (the HTTP-date form is ignored).
    public static let retryAfterHeader = "Retry-After"

    // Keychain credential written by Claude Code
    public static let keychainService = "Claude Code-credentials"
    public static let securityExecutable = "/usr/bin/security"
    /// Prints the generic-password secret (the credential JSON) to stdout.
    public static let securityCommand = "\(securityExecutable) find-generic-password -s \"\(keychainService)\" -w"

    // Credential JSON
    static let oauthKey = "claudeAiOauth"
    static let accessToken = "accessToken"
    static let refreshToken = "refreshToken"
    static let expiresAt = "expiresAt"

    // Usage response JSON
    static let fiveHourWindow = "five_hour"
    static let sevenDayWindow = "seven_day"
    static let utilization = "utilization"
    static let resetsAt = "resets_at"
}
