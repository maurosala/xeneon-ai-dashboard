import Foundation

/// Refuses every HTTP redirect of the usage request and of the token renewal: a redirected request would carry the
/// `Authorization` header or the refresh token to another URL. The 3xx response is returned as is, and the clients
/// treat it as a failure.
public final class UsageRedirectBlocker: NSObject, URLSessionTaskDelegate, Sendable {
    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
