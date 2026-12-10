import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Part B: one POST to the token endpoint, over a fake transport. No real network, fake tokens only.
struct OAuthTokenRefresherTests {
    private static let refreshToken = "fake-refresh-secret"

    /// A transport that records the request and answers as scripted.
    private final class FakeTransport: Sendable {
        enum Reply: Sendable {
            case http(status: Int, body: String, host: String = ClaudeOAuthKeys.tokenHost)
            case notHTTP
            case failure(URLError.Code)
        }

        private let reply: Reply
        private let requests = Mutex<[URLRequest]>([])

        init(_ reply: Reply) { self.reply = reply }

        var sent: [URLRequest] { requests.withLock { $0 } }

        func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
            requests.withLock { $0.append(request) }
            switch reply {
            case .http(let status, let body, let host):
                let url = URL(string: "https://\(host)/v1/oauth/token")!
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
            case .notHTTP:
                return (Data(), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
            case .failure(let code):
                throw URLError(code)
            }
        }
    }

    private func refresh(_ reply: FakeTransport.Reply) async -> (OAuthRefreshOutcome, FakeTransport) {
        let transport = FakeTransport(reply)
        let refresher = OAuthTokenRefresher(transport: { try await transport.send($0) })
        return (await refresher.refresh(refreshToken: Self.refreshToken), transport)
    }

    @Test func postsTheRefreshGrantAsJSONToPlatformClaudeCom() async throws {
        let (_, transport) = await refresh(.http(status: 200, body: #"{"access_token":"a","expires_in":60}"#))
        let request = try #require(transport.sent.first)
        #expect(transport.sent.count == 1)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://platform.claude.com/v1/oauth/token")
        #expect(request.url?.scheme == "https")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let sentBody = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: sentBody) as? [String: String])
        #expect(body == [
            "grant_type": "refresh_token", "refresh_token": Self.refreshToken,
            "client_id": "9d1c250a-e61b-44d9-88ed-5944d1962f5e",
        ])
        // The token only in the body: never in the URL or a header.
        #expect(!(request.url?.absoluteString.contains("secret") ?? true))
        #expect(!(request.allHTTPHeaderFields ?? [:]).values.contains { $0.contains("secret") })
    }

    @Test func mapsTheAnswers() async {
        let granted = OAuthTokenGrant(accessToken: "fake-access-2", expiresIn: 28800, refreshToken: "fake-refresh-2")
        let cases: [(FakeTransport.Reply, OAuthRefreshOutcome)] = [
            (.http(status: 200, body: #"{"access_token":"fake-access-2","expires_in":28800,"refresh_token":"fake-refresh-2","scope":"x"}"#), .granted(granted)),
            (.http(status: 200, body: "not json"), .failed(status: 200)),
            (.http(status: 400, body: #"{"error":"invalid_grant"}"#), .rejected),
            (.http(status: 401, body: ""), .rejected),
            (.http(status: 400, body: #"{"error":"invalid_request"}"#), .failed(status: 400)),
            (.http(status: 403, body: ""), .failed(status: 403)),
            (.http(status: 302, body: ""), .failed(status: 302)),
            (.http(status: 429, body: ""), .offline),
            (.http(status: 503, body: ""), .offline),
            (.http(status: 200, body: #"{"access_token":"a","expires_in":60}"#, host: "evil.example.com"), .failed(status: nil)),
            (.notHTTP, .failed(status: nil)),
            (.failure(.notConnectedToInternet), .offline),
            (.failure(.timedOut), .offline),
        ]
        for (reply, expected) in cases {
            #expect(await refresh(reply).0 == expected, "\(reply)")
        }
    }

    /// Failures carry the HTTP status only: never the body, never a token.
    @Test func failuresCarryNoBodyOrToken() async {
        let (outcome, _) = await refresh(.http(status: 418, body: #"{"error":"fake-refresh-secret leaked"}"#))
        var dumped = ""
        dump(outcome, to: &dumped)
        #expect(!dumped.contains("secret"))
        #expect(!"\(outcome)".contains("secret"))
    }
}
