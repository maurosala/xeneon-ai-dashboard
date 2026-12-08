import Foundation

/// One GET to Anthropic's usage endpoint. Never throws: every failure is an outcome. The token goes only into the
/// `Authorization` header, never into an outcome, a log or an error text.
public struct AnthropicUsageClient: Sendable {
    private typealias K = AnthropicUsageKeys

    private let session: URLSession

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
        return URLSession(configuration: configuration)
    }

    public func fetch(token: String, now: Date) async -> UsageFetchOutcome {
        guard let request = Self.request(token: token) else { return .failed(K.unrecognizedResponseMessage) }
        do {
            let (data, response) = try await session.data(for: request)
            guard let status = (response as? HTTPURLResponse)?.statusCode else { return .retryLater }
            return Self.outcome(status: status, data: data, now: now)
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

    private static func outcome(status: Int, data: Data, now: Date) -> UsageFetchOutcome {
        switch status {
        case K.statusOK:
            return AnthropicUsageParser.parse(data: data, observedAt: now).map(UsageFetchOutcome.limits)
                ?? .failed(K.unrecognizedResponseMessage)
        case K.statusUnauthorized, K.statusForbidden: return .unauthorized
        case K.statusTooManyRequests, K.serverErrorStatuses: return .retryLater
        default: return .failed(K.httpStatusMessagePrefix + String(status))
        }
    }
}
