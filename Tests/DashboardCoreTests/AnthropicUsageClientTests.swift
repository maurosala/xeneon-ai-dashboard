import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Answers every request of a session with the configured reply and remembers the last request. No real network.
private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    enum Reply {
        case response(status: Int, body: Data)
        case failure(URLError.Code)
    }

    struct State {
        var reply = Reply.response(status: 200, body: Data())
        var lastRequest: URLRequest?
    }

    static let state = Mutex(State())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let reply = Self.state.withLock { state -> Reply in
            state.lastRequest = request
            return state.reply
        }
        switch reply {
        case .response(let status, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    override func stopLoading() {}
}

/// The stub state is shared, so the tests of this suite run one at a time.
@Suite(.serialized) struct AnthropicUsageClientTests {
    private static let token = "sk-secret-token-123"
    private let now = Date(timeIntervalSince1970: 1_796_736_945)

    private func client(_ reply: StubURLProtocol.Reply) -> AnthropicUsageClient {
        StubURLProtocol.state.withLock { $0 = StubURLProtocol.State(reply: reply, lastRequest: nil) }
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
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "edge-dashboard")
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

    @Test(arguments: [429, 500, 503]) func tooManyAndServerErrorsRetryLater(status: Int) async {
        #expect(await client(.response(status: status, body: Data())).fetch(token: Self.token, now: now) == .retryLater)
    }

    @Test func transportErrorRetryLater() async {
        #expect(await client(.failure(.notConnectedToInternet)).fetch(token: Self.token, now: now) == .retryLater)
    }

    @Test func unparsable200Failed() async {
        let outcome = await client(.response(status: 200, body: Data("{}".utf8))).fetch(token: Self.token, now: now)
        #expect(outcome == .failed("risposta non riconosciuta"))
        #expect(!"\(outcome)".contains(Self.token))
    }

    @Test func otherStatusFailedWithCode() async {
        let outcome = await client(.response(status: 404, body: Data())).fetch(token: Self.token, now: now)
        #expect(outcome == .failed("HTTP 404"))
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
}
