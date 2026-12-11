import Foundation
import Testing
@testable import DashboardCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/codex"))
    return try Data(contentsOf: url)
}

/// The `result` (or `params`) member of a whole JSON-RPC fixture message.
private func member(_ name: String, _ key: String) throws -> Data {
    let object = try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    return try JSONSerialization.data(withJSONObject: try #require(object[key]), options: .fragmentsAllowed)
}

private let readFixture = "rate-limits-read-0.174.0-alpha.17"

@Suite struct CodexAppServerDecoderTests {
    @Test func frameClassifiesResponseErrorNotificationAndServerRequest() throws {
        let response = try CodexAppServerDecoder.message(from: Data(#"{"id":1,"result":{}}"#.utf8))
        #expect(response == .response(id: .number(1), result: Data("{}".utf8)))
        let error = try CodexAppServerDecoder.message(from: Data(#"{"id":"a","error":{"code":-32600,"message":"x"}}"#.utf8))
        #expect(error == .error(id: .string("a"), code: -32600, message: "x"))
        let note = try CodexAppServerDecoder.message(from: Data(#"{"method":"account/updated","params":{}}"#.utf8))
        #expect(note == .notification(method: "account/updated", params: Data("{}".utf8)))
        let request = try CodexAppServerDecoder.message(from: Data(#"{"id":7,"method":"item/tool/requestUserInput","params":{}}"#.utf8))
        #expect(request == .serverRequest(id: .number(7), method: "item/tool/requestUserInput", params: Data("{}".utf8)))
        let nullResult = try CodexAppServerDecoder.message(from: Data(#"{"id":2,"result":null}"#.utf8))
        #expect(nullResult == .response(id: .number(2), result: Data("null".utf8)))
    }

    @Test func frameRejectsNonObjectAndMissingMembers() {
        for line in ["[]", "{}", #"{"id":1}"#, "nope"] {
            #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.message(from: Data(line.utf8)) }
        }
    }

    @Test func accountDecodesChatGPTPlan() throws {
        let account = try CodexAppServerDecoder.account(from: member("account-read-chatgpt-0.174.0-alpha.17", "result"))
        #expect(account == .chatgpt(plan: "team"))
    }

    @Test func accountSignedOutAndAPIKey() throws {
        #expect(try CodexAppServerDecoder.account(from: member("account-read-signed-out", "result")) == .signedOut)
        #expect(try CodexAppServerDecoder.account(from: member("account-read-api-key", "result")) == .apiKey)
        let gcp = Data(#"{"account":{"type":"gcp"},"requiresOpenaiAuth":false}"#.utf8)
        #expect(try CodexAppServerDecoder.account(from: gcp) == .otherProvider("gcp"))
    }

    /// `"account": null` is signed out; a result without an `account` member at all is a shape we do not know.
    @Test func accountNullIsSignedOutButAbsentIsUnsupported() throws {
        let null = Data(#"{"account":null,"requiresOpenaiAuth":true}"#.utf8)
        #expect(try CodexAppServerDecoder.account(from: null) == .signedOut)
        let absent = Data(#"{"requiresOpenaiAuth":true}"#.utf8)
        #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.account(from: absent) }
        let wrongType = Data(#"{"account":"chatgpt"}"#.utf8)
        #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.account(from: wrongType) }
    }

    @Test func rateLimitsReadPrefersCodexBucket() throws {
        let snapshot = try CodexAppServerDecoder.rateLimits(from: member(readFixture, "result"))
        #expect(snapshot.primary == CodexRateLimitWindow(usedPercent: 0, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_796_785_065)))
        #expect(snapshot.secondary?.usedPercent == 17)
        #expect(snapshot.secondary?.windowMinutes == 10_080)
        #expect(!snapshot.limitReached)
        let observed = Date(timeIntervalSince1970: 1_800_000_000)
        let limits = try #require(snapshot.providerLimits(observedAt: observed))
        #expect(limits.fiveHour?.usedPercent == 0)
        #expect(limits.weekly?.usedPercent == 17)
        #expect(limits.source == .codexAppServer)
        #expect(limits.provider == .codex)
        #expect(limits.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1_796_785_065))
        #expect(limits.observedAt == observed)
    }

    @Test func rateLimitsPrefersCodexBucketOverSingleBucket() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":1,"windowDurationMins":300,"resetsAt":10}},
         "rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":9,"windowDurationMins":300,"resetsAt":10}}}}
        """#
        #expect(try CodexAppServerDecoder.rateLimits(from: Data(json.utf8)).primary?.usedPercent == 9)
    }

    @Test func rateLimitsFallsBackToSingleBucketWhenMapAbsent() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":3,"windowDurationMins":300,"resetsAt":10},
                       "secondary":{"usedPercent":8,"windowDurationMins":10080,"resetsAt":20}},
         "rateLimitsByLimitId":null}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        #expect(snapshot.primary?.usedPercent == 3)
        #expect(snapshot.secondary?.usedPercent == 8)
    }

    @Test func rateLimitsMapPresentWithoutCodexKeyShowsNothing() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":3,"windowDurationMins":300,"resetsAt":10}},
         "rateLimitsByLimitId":{"other":{"primary":{"usedPercent":9,"windowDurationMins":300,"resetsAt":10}}}}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        #expect(snapshot.primary == nil)
        #expect(snapshot.secondary == nil)
        #expect(snapshot.providerLimits(observedAt: Date()) == nil)
    }

    /// The single bucket is Codex's only when its `limitId` is absent, null or `codex`: another bucket's figures
    /// never become a Codex reading, in a read result or in an `account/rateLimits/updated` params.
    @Test func rateLimitsSingleBucketOfAnotherLimitShowsNothing() throws {
        let window = #""primary":{"usedPercent":9,"windowDurationMins":300,"resetsAt":10}"#
        let read = #"{"rateLimits":{"limitId":"codex_other",\#(window)},"rateLimitsByLimitId":null}"#
        let updated = #"{"rateLimits":{"limitId":"codex_other",\#(window)}}"#
        for json in [read, updated] {
            let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
            #expect(snapshot == CodexRateLimitsSnapshot(primary: nil, secondary: nil))
        }
        for limitId in [#""limitId":"codex","#, #""limitId":null,"#, ""] {
            let json = #"{"rateLimits":{\#(limitId)\#(window)}}"#
            #expect(try CodexAppServerDecoder.rateLimits(from: Data(json.utf8)).primary?.usedPercent == 9)
        }
    }

    @Test func rateLimitsAcceptsOverQuotaButRejectsAbsurdPercent() throws {
        func json(_ used: String) -> Data {
            Data(#"{"rateLimits":{"primary":{"usedPercent":\#(used),"windowDurationMins":300,"resetsAt":10}}}"#.utf8)
        }
        #expect(try CodexAppServerDecoder.rateLimits(from: json("120")).primary?.usedPercent == 120)
        #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.rateLimits(from: json("1e30")) }
    }

    @Test func rateLimitsDropsUnknownDurationsAndIncompleteWindows() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":3,"windowDurationMins":60,"resetsAt":10},
                       "secondary":{"usedPercent":8,"windowDurationMins":10080,"resetsAt":null}}}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        #expect(snapshot.providerLimits(observedAt: Date()) == nil)
    }

    /// A plan with a weekly limit only (seen live: `self_serve_business_prolite`, `secondary: null`): no window of
    /// 300 minutes at all, so the five-hour one is not offered, which is not the same as missing data.
    @Test func weeklyOnlyPlanMarksTheFiveHourWindowNotOffered() throws {
        let json = #"""
        {"rateLimitsByLimitId":{"codex":{"limitId":"codex",
         "primary":{"usedPercent":0,"windowDurationMins":10080,"resetsAt":1797591432},"secondary":null}}}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        let limits = try #require(snapshot.providerLimits(observedAt: Date(timeIntervalSince1970: 1_797_000_000)))
        #expect(limits.fiveHour == nil)
        #expect(limits.weekly?.windowMinutes == 10_080)
        #expect(limits.windowsNotOffered == [.fiveHour])
    }

    /// A 300-minute window that is there but unreadable (no reset) is missing data, never "not offered".
    @Test func unreadableFiveHourWindowIsNotMarkedNotOffered() throws {
        let json = #"""
        {"rateLimits":{"primary":{"usedPercent":5,"windowDurationMins":300},
                       "secondary":{"usedPercent":8,"windowDurationMins":10080,"resetsAt":20}}}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        let limits = try #require(snapshot.providerLimits(observedAt: Date()))
        #expect(limits.fiveHour == nil)
        #expect(limits.windowsNotOffered == nil)
    }

    @Test func bothWindowsPresentMarkNothingNotOffered() throws {
        let snapshot = try CodexAppServerDecoder.rateLimits(from: member(readFixture, "result"))
        #expect(try #require(snapshot.providerLimits(observedAt: Date())).windowsNotOffered == nil)
    }

    @Test func rateLimitsRejectsNegativePercent() {
        let json = #"{"rateLimits":{"primary":{"usedPercent":-1,"windowDurationMins":300,"resetsAt":10}}}"#
        #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.rateLimits(from: Data(json.utf8)) }
    }

    @Test func sparseUpdateMergesIntoLastSnapshot() throws {
        let read = try CodexAppServerDecoder.rateLimits(from: member(readFixture, "result"))
        let update = try CodexAppServerDecoder.rateLimits(from: member("rate-limits-updated-sparse", "params"))
        #expect(update.secondary == nil)
        let merged = read.merging(update)
        #expect(merged.primary?.usedPercent == 4)
        #expect(merged.secondary?.usedPercent == 17)
    }

    @Test func limitReachedFollowsReachedType() throws {
        let json = #"{"rateLimits":{"rateLimitReachedType":"primary","primary":{"usedPercent":100,"windowDurationMins":300,"resetsAt":10}}}"#
        #expect(try CodexAppServerDecoder.rateLimits(from: Data(json.utf8)).limitReached)
    }

    @Test func unknownFieldsAreIgnored() throws {
        let json = #"""
        {"extra":1,"rateLimits":{"x":[1],"primary":{"usedPercent":2.5,"windowDurationMins":300,"resetsAt":10,"new":{}},
                                 "secondary":null,"future":"v"}}
        """#
        let snapshot = try CodexAppServerDecoder.rateLimits(from: Data(json.utf8))
        #expect(snapshot.primary?.usedPercent == 3)
        let account = Data(#"{"account":{"type":"chatgpt","planType":"pro","newField":1},"more":true}"#.utf8)
        #expect(try CodexAppServerDecoder.account(from: account) == .chatgpt(plan: "pro"))
    }

    // MARK: Thread names (L2)

    @Test func threadReadGivesOnlyTheName() throws {
        let named = Data(#"{"thread":{"id":"t","name":"Elenca i file in Downloads","preview":"SECRET","first_user_message":"SECRET"}}"#.utf8)
        #expect(try CodexAppServerDecoder.threadName(from: named) == "Elenca i file in Downloads")
        for unnamed in [#"{"thread":{"id":"t","name":null,"preview":"SECRET"}}"#, #"{"thread":{"id":"t"}}"#, #"{"thread":{"name":7}}"#] {
            #expect(try CodexAppServerDecoder.threadName(from: Data(unnamed.utf8)) == nil, "\(unnamed)")
        }
        for bad in [#"{}"#, #"{"thread":null}"#, #"[1]"#] {
            #expect(throws: CodexAppServerError.self) { try CodexAppServerDecoder.threadName(from: Data(bad.utf8)) }
        }
    }

    @Test func threadNameUpdatedNotification() throws {
        let renamed = Data(#"{"threadId":"t","threadName":"Rinominata"}"#.utf8)
        #expect(try CodexAppServerDecoder.threadNameUpdate(from: renamed) == CodexThreadName(threadId: "t", name: "Rinominata"))
        let cleared = Data(#"{"threadId":"t","threadName":null}"#.utf8)
        #expect(try CodexAppServerDecoder.threadNameUpdate(from: cleared) == CodexThreadName(threadId: "t", name: nil))
        #expect(throws: CodexAppServerError.self) {
            try CodexAppServerDecoder.threadNameUpdate(from: Data(#"{"threadName":"x"}"#.utf8))
        }
    }
}
