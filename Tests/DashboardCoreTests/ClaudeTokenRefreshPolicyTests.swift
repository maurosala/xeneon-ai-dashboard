import Foundation
import Testing
@testable import DashboardCore

/// Part B: when to renew the Claude Code token, how the answer is read and how the keychain JSON is merged. Fake
/// token strings only.
struct ClaudeTokenRefreshPolicyTests {
    private let now = Date(timeIntervalSince1970: 1_796_895_000)

    // MARK: Needs refresh

    @Test func refreshOnlyWhenExpiredOrWithinTheMargin() {
        let margin = AppConstants.claudeTokenRefreshMargin
        #expect(margin == 300)
        #expect(ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now.addingTimeInterval(-1), now: now))
        #expect(ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now, now: now))
        #expect(ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now.addingTimeInterval(margin - 1), now: now))
        #expect(ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now.addingTimeInterval(margin), now: now))
        #expect(!ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now.addingTimeInterval(margin + 1), now: now))
        #expect(!ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: now.addingTimeInterval(3600), now: now))
    }

    // MARK: Response

    @Test func decodesTheTokenResponse() throws {
        let full = #"{"token_type":"Bearer","access_token":"fake-access-2","expires_in":28800,"refresh_token":"fake-refresh-2","scope":"user:inference user:profile"}"#
        let grant = try #require(ClaudeTokenRefreshPolicy.grant(from: Data(full.utf8)))
        #expect(grant.accessToken == "fake-access-2")
        #expect(grant.refreshToken == "fake-refresh-2")
        #expect(grant.expiresIn == 28800)

        let noRefresh = #"{"access_token":"fake-access-3","expires_in":3600.5}"#
        let kept = try #require(ClaudeTokenRefreshPolicy.grant(from: Data(noRefresh.utf8)))
        #expect(kept.refreshToken == nil)
        #expect(kept.expiresIn == 3600.5)
        #expect(ClaudeTokenRefreshPolicy.grant(from: Data(#"{"access_token":"a","expires_in":60,"refresh_token":""}"#.utf8))?.refreshToken == nil)

        for bad in [
            #"{"expires_in":3600}"#, #"{"access_token":"","expires_in":3600}"#, #"{"access_token":"a"}"#,
            #"{"access_token":"a","expires_in":"3600"}"#, #"{"access_token":"a","expires_in":true}"#,
            #"{"access_token":"a","expires_in":0}"#, #"{"access_token":"a","expires_in":-5}"#, "[]", "not json", "",
        ] {
            #expect(ClaudeTokenRefreshPolicy.grant(from: Data(bad.utf8)) == nil, "\(bad)")
        }
    }

    @Test func grantDescriptionHidesTheTokens() throws {
        let grant = try #require(ClaudeTokenRefreshPolicy.grant(
            from: Data(#"{"access_token":"fake-access-secret","expires_in":60,"refresh_token":"fake-refresh-secret"}"#.utf8)
        ))
        var dumped = ""
        dump(grant, to: &dumped)
        for text in ["\(grant)", String(reflecting: grant), dumped] {
            #expect(!text.contains("secret"))
        }
    }

    /// 400 with `invalid_grant` (or another error that says the grant or client is refused), and any 401: rejected.
    @Test func recognisesARejectedRefresh() {
        func rejected(_ status: Int, _ body: String) -> Bool {
            ClaudeTokenRefreshPolicy.isRejection(status: status, body: Data(body.utf8))
        }
        #expect(rejected(400, #"{"error":"invalid_grant","error_description":"Refresh token not found or invalid"}"#))
        #expect(rejected(400, #"{"error":"invalid_client"}"#))
        #expect(rejected(400, #"{"error":"unauthorized_client"}"#))
        #expect(rejected(401, #"{"error":"invalid_grant"}"#))
        #expect(rejected(401, ""))
        #expect(!rejected(400, #"{"error":"invalid_request"}"#))
        #expect(!rejected(400, "not json"))
        #expect(!rejected(403, #"{"error":"invalid_grant"}"#))
        #expect(!rejected(500, #"{"error":"invalid_grant"}"#))
    }

    // MARK: Merge

    private let stored = """
        {"claudeAiOauth":{"accessToken":"fake-access-1","refreshToken":"fake-refresh-1","expiresAt":1796890000000,\
        "scopes":["user:inference","user:profile","user:sessions:claude_code"],"subscriptionType":"max",\
        "rateLimitTier":"default_claude_max_20x","refreshTokenExpiresAt":1799000000000,"subscriptionTypeSource":"api",\
        "isTeam":false,"futureField":null,"nested":{"a":[1,2.5,"x"]}},\
        "mcpOAuth":{"server|abc":{"accessToken":"other-fake","expiresAt":0}},"version":3}
        """

    private func object(_ data: Data?) throws -> [String: Any] {
        let data = try #require(data)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// Only `accessToken`, `refreshToken` and `expiresAt` change; every other key and value stays (as data).
    @Test func mergeChangesOnlyTheTokensAndExpiry() throws {
        let grant = OAuthTokenGrant(accessToken: "fake-access-2", expiresIn: 28800, refreshToken: "fake-refresh-2")
        let merged = try object(ClaudeTokenRefreshPolicy.merged(Data(stored.utf8), with: grant, now: now))
        let before = try object(Data(stored.utf8))

        var oauth = try #require(merged["claudeAiOauth"] as? [String: Any])
        #expect(oauth["accessToken"] as? String == "fake-access-2")
        #expect(oauth["refreshToken"] as? String == "fake-refresh-2")
        #expect((oauth["expiresAt"] as? NSNumber)?.int64Value == 1_796_923_800_000)
        // Put the three old values back: the rest must equal the stored item.
        let oldOAuth = try #require(before["claudeAiOauth"] as? [String: Any])
        for key in ["accessToken", "refreshToken", "expiresAt"] { oauth[key] = oldOAuth[key] }
        var restored = merged
        restored["claudeAiOauth"] = oauth
        #expect(NSDictionary(dictionary: restored).isEqual(to: before))
        #expect((oauth["isTeam"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true)
    }

    @Test func mergeKeepsTheOldRefreshTokenWhenNoneIsReturned() throws {
        let grant = OAuthTokenGrant(accessToken: "fake-access-2", expiresIn: 3600, refreshToken: nil)
        let merged = try object(ClaudeTokenRefreshPolicy.merged(Data(stored.utf8), with: grant, now: now))
        let oauth = try #require(merged["claudeAiOauth"] as? [String: Any])
        #expect(oauth["refreshToken"] as? String == "fake-refresh-1")
        #expect(oauth["accessToken"] as? String == "fake-access-2")
    }

    @Test func mergeRefusesAnItemOfAnotherShape() {
        let grant = OAuthTokenGrant(accessToken: "a", expiresIn: 60, refreshToken: nil)
        for bad in ["[]", "not json", #"{"other":{}}"#, #"{"claudeAiOauth":"x"}"#] {
            #expect(ClaudeTokenRefreshPolicy.merged(Data(bad.utf8), with: grant, now: now) == nil, "\(bad)")
        }
    }
}
