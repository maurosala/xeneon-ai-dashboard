import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Answers every request of a session with the configured reply and remembers the requests. No real network.
private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    enum Reply {
        case response(status: Int, body: Data, headers: [String: String] = [:], url: URL? = nil)
        /// A 302 to `location`; when followed, the next request gets an empty 200.
        case redirect(location: URL)
        case failure(URLError.Code)
    }

    struct State {
        var reply = Reply.response(status: 200, body: Data())
        var requests: [URLRequest] = []
        var lastRequest: URLRequest? { requests.last }
    }

    static let state = Mutex(State())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (reply, isFirst) = Self.state.withLock { state -> (Reply, Bool) in
            state.requests.append(request)
            return (state.reply, state.requests.count == 1)
        }
        switch reply {
        case .response(let status, let body, let headers, let url):
            respond(status: status, body: body, headers: headers, url: url ?? request.url!)
        case .redirect(let location) where isFirst:
            let response = HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: nil,
                                           headerFields: ["Location": location.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: location), redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case .redirect:
            respond(status: 200, body: Data(), headers: [:], url: request.url!)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    private func respond(status: Int, body: Data, headers: [String: String], url: URL) {
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The stub state is shared, so the tests of this suite run one at a time.
@Suite(.serialized) struct AnthropicUsageClientTests {
    private static let token = "sk-secret-token-123"
    private let now = Date(timeIntervalSince1970: 1_796_736_945)

    private func client(_ reply: StubURLProtocol.Reply) -> AnthropicUsageClient {
        StubURLProtocol.state.withLock { $0 = StubURLProtocol.State(reply: reply) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return AnthropicUsageClient(session: URLSession(configuration: configuration))
    }

    private func fixture() throws -> Data {
        let url = try #require(Bundle.module.url(forResource: "anthropic-usage", withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    @Test func sendsBearerBetaAndUserAgentToUsageURL() async throws {
        let client = client(.response(status: 200, body: try fixture()))
        _ = await client.fetch(token: Self.token, now: now)

        let request = try #require(StubURLProtocol.state.withLock { $0.lastRequest })
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == AnthropicUsageKeys.usageURL)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.token)")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "xeneon-ai-dashboard")
        #expect(request.timeoutInterval == AppConstants.usageRequestTimeout)
    }

    @Test func ok200GivesLimits() async throws {
        let outcome = await client(.response(status: 200, body: try fixture())).fetch(token: Self.token, now: now)
        guard case .limits(let limits) = outcome else { Issue.record("expected limits, got \(outcome)"); return }
        #expect(limits.fiveHour?.usedPercent == 18)
        #expect(limits.observedAt == now)
    }

    @Test(arguments: [401, 403]) func unauthorized(status: Int) async {
        #expect(await client(.response(status: status, body: Data())).fetch(token: Self.token, now: now) == .unauthorized)
    }

    @Test(arguments: [500, 503]) func serverErrorsRetryLater(status: Int) async {
        #expect(await client(.response(status: status, body: Data())).fetch(token: Self.token, now: now) == .retryLater)
    }

    @Test func transportErrorRetryLater() async {
        #expect(await client(.failure(.notConnectedToInternet)).fetch(token: Self.token, now: now) == .retryLater)
    }

    @Test func unparsable200Failed() async {
        let outcome = await client(.response(status: 200, body: Data("{}".utf8))).fetch(token: Self.token, now: now)
        #expect(outcome == .failed)
        #expect(!"\(outcome)".contains(Self.token))
    }

    @Test func otherStatusFailed() async {
        #expect(await client(.response(status: 404, body: Data())).fetch(token: Self.token, now: now) == .failed)
    }

    @Test func tooManyRequestsWithoutRetryAfterIsRateLimitedWithNoHint() async {
        let outcome = await client(.response(status: 429, body: Data())).fetch(token: Self.token, now: now)
        #expect(outcome == .rateLimited(retryAfter: nil))
    }

    @Test func tooManyRequestsHonoursRetryAfterSeconds() async {
        let reply = StubURLProtocol.Reply.response(status: 429, body: Data(), headers: ["Retry-After": "900"])
        #expect(await client(reply).fetch(token: Self.token, now: now) == .rateLimited(retryAfter: 900))
    }

    @Test(arguments: ["Wed, 21 Oct 2026 07:28:00 GMT", "-5", "inf", ""])
    func unusableRetryAfterIsIgnored(value: String) async {
        let reply = StubURLProtocol.Reply.response(status: 429, body: Data(), headers: ["Retry-After": value])
        #expect(await client(reply).fetch(token: Self.token, now: now) == .rateLimited(retryAfter: nil))
    }

    /// M1: a redirect would carry the Authorization header to another URL, so it is never followed.
    @Test func redirectIsNotFollowed() async throws {
        let elsewhere = try #require(URL(string: "https://example.com/steal"))
        let outcome = await client(.redirect(location: elsewhere)).fetch(token: Self.token, now: now)
        #expect(outcome == .failed)
        let requests = StubURLProtocol.state.withLock { $0.requests }
        #expect(requests.count == 1)
        #expect(requests.allSatisfy { $0.url?.host == AnthropicUsageKeys.host })
    }

    @Test func responseFromAnotherHostIsRejected() async throws {
        let elsewhere = try #require(URL(string: "https://example.com/api/oauth/usage"))
        let reply = StubURLProtocol.Reply.response(status: 200, body: try fixture(), url: elsewhere)
        #expect(await client(reply).fetch(token: Self.token, now: now) == .failed)
    }
}

@Suite struct AnthropicUsageClientDefaultSessionTests {
    @Test func defaultSessionKeepsNothingOnDisk() {
        let configuration = AnthropicUsageClient.makeSession().configuration
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(configuration.timeoutIntervalForRequest == AppConstants.usageRequestTimeout)
    }

    @Test func defaultSessionRefusesRedirects() {
        #expect(AnthropicUsageClient.makeSession().delegate is UsageRedirectBlocker)
    }
}
