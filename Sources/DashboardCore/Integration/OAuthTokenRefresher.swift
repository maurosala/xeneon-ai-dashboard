import Foundation

/// One POST to Claude Code's token endpoint (`ClaudeOAuthKeys.tokenURL`) with the refresh grant. Never throws: every
/// failure is an outcome carrying at most the HTTP status, never a body or a token. The refresh token goes only into
/// the JSON body. Redirects are never followed (the default transport's `UsageRedirectBlocker`) and an answer from
/// any host but `ClaudeOAuthKeys.tokenHost` is refused, like the usage client does for `api.anthropic.com`.
public struct OAuthTokenRefresher: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private typealias Keys = ClaudeOAuthKeys

    private let transport: Transport

    /// `transport` sends one request; tests inject a fake, so no request ever leaves the test.
    public init(transport: @escaping Transport = OAuthTokenRefresher.defaultTransport) {
        self.transport = transport
    }

    /// An ephemeral session (no cache, cookies or credentials on disk) that refuses every redirect.
    public static let defaultTransport: Transport = { request in
        try await sharedSession.data(for: request, delegate: UsageRedirectBlocker())
    }

    private static let sharedSession = AnthropicUsageClient.makeSession()

    public func refresh(refreshToken: String) async -> OAuthRefreshOutcome {
        guard let request = Self.request(refreshToken: refreshToken) else { return .failed(status: nil) }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            return .offline
        }
        guard let http = response as? HTTPURLResponse, http.url?.host == Keys.tokenHost else { return .failed(status: nil) }
        return Self.outcome(status: http.statusCode, body: data)
    }

    private static func request(refreshToken: String) -> URLRequest? {
        guard let url = URL(string: Keys.tokenURL), url.scheme == Keys.httpsScheme,
              let body = try? JSONSerialization.data(withJSONObject: [
                  Keys.grantTypeKey: Keys.refreshTokenGrant,
                  Keys.refreshTokenKey: refreshToken,
                  Keys.clientIdKey: Keys.clientId,
              ], options: [.sortedKeys]) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: AppConstants.claudeTokenRefreshTimeout)
        request.httpMethod = Keys.httpMethod
        request.httpBody = body
        request.setValue(Keys.jsonContentType, forHTTPHeaderField: Keys.contentTypeHeader)
        request.setValue(AnthropicUsageKeys.userAgentValue, forHTTPHeaderField: AnthropicUsageKeys.userAgentHeader)
        return request
    }

    private static func outcome(status: Int, body: Data) -> OAuthRefreshOutcome {
        if status == Keys.statusOK {
            return ClaudeTokenRefreshPolicy.grant(from: body).map(OAuthRefreshOutcome.granted) ?? .failed(status: status)
        }
        if ClaudeTokenRefreshPolicy.isRejection(status: status, body: body) { return .rejected }
        if status == Keys.statusTooManyRequests || Keys.serverErrorStatuses.contains(status) { return .offline }
        return .failed(status: status)
    }
}
