import Foundation

/// One GET to Anthropic's usage endpoint. Never throws: every failure is an outcome. The token goes only into the
/// `Authorization` header, never into an outcome, a log or an error text. Redirects are never followed and an answer
/// from any host but `AnthropicUsageKeys.host` is rejected.
public struct AnthropicUsageClient: Sendable {
    private typealias K = AnthropicUsageKeys

    private let session: URLSession
    private let redirectBlocker = UsageRedirectBlocker()

    /// The default session is ephemeral and keeps no cache, cookies or credentials, so nothing about a request
    /// (the token included) is ever written to disk.
    public init(session: URLSession = AnthropicUsageClient.makeSession()) {
        self.session = session
    }

    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = AppConstants.usageRequestTimeout
        return URLSession(configuration: configuration, delegate: UsageRedirectBlocker(), delegateQueue: nil)
    }

    public func fetch(token: String, now: Date) async -> UsageFetchOutcome {
        guard let request = Self.request(token: token) else { return .failed }
        do {
            // Also per task, so a session built elsewhere (tests, callers) never follows a redirect either.
            let (data, response) = try await session.data(for: request, delegate: redirectBlocker)
            guard let response = response as? HTTPURLResponse else { return .retryLater }
            guard response.url?.host == K.host else { return .failed }
            return Self.outcome(response: response, data: data, now: now)
        } catch {
            return .retryLater
        }
    }

    private static func request(token: String) -> URLRequest? {
        guard let url = URL(string: K.usageURL) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: AppConstants.usageRequestTimeout)
        request.httpMethod = K.httpMethod
        request.setValue(K.bearerPrefix + token, forHTTPHeaderField: K.authorizationHeader)
        request.setValue(K.betaValue, forHTTPHeaderField: K.betaHeader)
        request.setValue(K.userAgentValue, forHTTPHeaderField: K.userAgentHeader)
        return request
    }

    private static func outcome(response: HTTPURLResponse, data: Data, now: Date) -> UsageFetchOutcome {
        switch response.statusCode {
        case K.statusOK:
            return AnthropicUsageParser.parse(data: data, observedAt: now).map(UsageFetchOutcome.limits) ?? .failed
        case K.statusUnauthorized, K.statusForbidden: return .unauthorized
        case K.statusTooManyRequests: return .rateLimited(retryAfter: retryAfter(response))
        case K.serverErrorStatuses: return .retryLater
        default: return .failed
        }
    }

    /// `Retry-After` in seconds; nil when missing, an HTTP date, negative or not finite.
    private static func retryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: K.retryAfterHeader),
              let seconds = TimeInterval(value.trimmingCharacters(in: .whitespaces)),
              seconds.isFinite, seconds >= 0 else { return nil }
        return seconds
    }
}
