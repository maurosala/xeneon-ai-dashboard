import Foundation

/// Pure rules of the Claude Code token renewal: when it is due, how the token endpoint's answer is read and how the
/// renewed tokens are merged into the Keychain item's JSON. Never logs, never keeps a token.
public enum ClaudeTokenRefreshPolicy {
    private typealias Keys = ClaudeOAuthKeys
    private typealias Item = AnthropicUsageKeys
    private typealias Object = [String: Any]

    /// The access token has expired or expires within `claudeTokenRefreshMargin`.
    public static func needsRefresh(expiresAt: Date, now: Date) -> Bool {
        expiresAt.timeIntervalSince(now) <= AppConstants.claudeTokenRefreshMargin
    }

    /// A 200 body: `access_token` (a non-empty string), `expires_in` (a positive number) and, when present and not
    /// empty, `refresh_token`. Other fields (`scope`, `token_type`) are ignored. `nil` for anything else.
    static func grant(from body: Data) -> OAuthTokenGrant? {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? Object,
              let accessToken = object[Keys.accessTokenKey] as? String, !accessToken.isEmpty,
              let expiresIn = positiveNumber(object[Keys.expiresInKey]) else { return nil }
        let refreshToken = (object[Keys.refreshTokenKey] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return OAuthTokenGrant(accessToken: accessToken, expiresIn: expiresIn, refreshToken: refreshToken)
    }

    /// Whether a failed answer refuses the grant itself: any 401, or a 400 whose `error` is one of
    /// `ClaudeOAuthKeys.rejectionErrors`. Only the `error` code is read from the body.
    static func isRejection(status: Int, body: Data) -> Bool {
        if status == Keys.statusUnauthorized { return true }
        guard status == Keys.statusBadRequest,
              let object = try? JSONSerialization.jsonObject(with: body) as? Object,
              let error = object[Keys.errorKey] as? String else { return false }
        return Keys.rejectionErrors.contains(error)
    }

    /// The item's JSON with `accessToken`, `refreshToken` (when the grant has one) and `expiresAt` (now plus
    /// `expires_in`, in milliseconds) replaced in `claudeAiOauth`; every other key and value is kept. `nil` when the
    /// item is not an object with a `claudeAiOauth` object.
    static func merged(_ item: Data, with grant: OAuthTokenGrant, now: Date) -> Data? {
        guard var root = try? JSONSerialization.jsonObject(with: item) as? Object,
              var oauth = root[Item.oauthKey] as? Object else { return nil }
        oauth[Item.accessToken] = grant.accessToken
        if let refreshToken = grant.refreshToken { oauth[Item.refreshToken] = refreshToken }
        let expiresAt = (now.timeIntervalSince1970 + grant.expiresIn) * AppConstants.millisecondsPerSecond
        oauth[Item.expiresAt] = NSNumber(value: Int64(expiresAt.rounded()))
        root[Item.oauthKey] = oauth
        return try? JSONSerialization.data(withJSONObject: root, options: [.withoutEscapingSlashes])
    }

    /// A JSON number (not a boolean) above zero.
    private static func positiveNumber(_ value: Any?) -> TimeInterval? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let seconds = number.doubleValue
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }
}
