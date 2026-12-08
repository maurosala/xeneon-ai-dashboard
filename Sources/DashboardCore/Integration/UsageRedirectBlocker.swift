import Foundation

/// Refuses every HTTP redirect of the usage request: a redirected request would carry the `Authorization` header
/// (the token) to another URL. The 3xx response is returned as is, and the client treats it as `.failed`.
public final class UsageRedirectBlocker: NSObject, URLSessionTaskDelegate, Sendable {
    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
