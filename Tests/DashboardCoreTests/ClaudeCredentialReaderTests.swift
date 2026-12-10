import Foundation
import Testing
@testable import DashboardCore

struct ClaudeCredentialReaderTests {
    private func reader(_ json: String) -> ClaudeCredentialReader {
        ClaudeCredentialReader(run: { Data(json.utf8) })
    }

    @Test func readsTokenAndExpiry() {
        let credential = reader(#"{"claudeAiOauth":{"accessToken":"t-1","expiresAt":1796763000000,"refreshToken":"r"}}"#).read()
        #expect(credential?.accessToken == "t-1")
        #expect(credential?.expiresAt == Date(timeIntervalSince1970: 1_796_763_000))
    }

    @Test func toleratesTrailingNewline() {
        #expect(reader("{\"claudeAiOauth\":{\"accessToken\":\"t\",\"expiresAt\":1000}}\n").read()?.accessToken == "t")
    }

    @Test func emptyOutputGivesNil() {
        #expect(ClaudeCredentialReader(run: { Data() }).read() == nil)
    }

    @Test func missingAccessTokenGivesNil() {
        #expect(reader(#"{"claudeAiOauth":{"expiresAt":1796763000000}}"#).read() == nil)
        #expect(reader(#"{"other":{}}"#).read() == nil)
    }

    @Test func missingExpiryGivesNil() {
        #expect(reader(#"{"claudeAiOauth":{"accessToken":"t-1"}}"#).read() == nil)
    }

    @Test func descriptionHidesToken() throws {
        let credential = try #require(reader(#"{"claudeAiOauth":{"accessToken":"t-1","expiresAt":1796763000000}}"#).read())
        #expect(!String(describing: credential).contains("t-1"))
        #expect(!"\(credential)".contains("t-1"))
    }

    /// Part B: the whole item for a renewal: its JSON, the credential and the refresh token, all hidden from text.
    @Test func readsTheItemForARenewal() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"t-secret","expiresAt":1796763000000,"refreshToken":"r-secret"},"other":1}"#
        let item = try #require(reader(json).readItem())
        #expect(item.json == Data(json.utf8))
        #expect(item.credential == ClaudeCredential(accessToken: "t-secret", expiresAt: Date(timeIntervalSince1970: 1_796_763_000)))
        #expect(item.refreshToken == "r-secret")
        var dumped = ""
        dump(item, to: &dumped)
        for text in ["\(item)", String(reflecting: item), dumped] { #expect(!text.contains("secret")) }
        // No refresh token: the item still reads (the usage poll can use it), renewal will refuse.
        #expect(try #require(reader(#"{"claudeAiOauth":{"accessToken":"t","expiresAt":1000}}"#).readItem()).refreshToken == nil)
        #expect(reader(#"{"other":{}}"#).readItem() == nil)
    }

    @Test func debugDescriptionAndReflectionHideToken() {
        let credential = ClaudeCredential(accessToken: "t-secret", expiresAt: Date(timeIntervalSince1970: 1_796_763_000))
        var dumped = ""
        dump(credential, to: &dumped)
        #expect(!dumped.contains("t-secret"))
        #expect(!String(reflecting: credential).contains("t-secret"))
    }
}
