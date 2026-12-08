import Foundation
import Testing
@testable import DashboardCore

struct ClaudeLimitsParserTests {
    private let observedAt = Date(timeIntervalSince1970: 1_796_715_701)

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    @Test func parsesCapturedStatusLineLimits() throws {
        let limits = try #require(ClaudeLimitsParser.parse(data: try fixture("statusline-input"), observedAt: observedAt))
        #expect(limits.provider == .claude)
        #expect(limits.observedAt == observedAt)
        #expect(limits.fiveHour == LimitWindow(usedPercent: 62, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_796_733_705)))
        #expect(limits.weekly == LimitWindow(usedPercent: 34, windowMinutes: 10_080, resetsAt: Date(timeIntervalSince1970: 1_796_981_097)))
    }

    @Test func statusLineWithoutRateLimitsIsNil() throws {
        #expect(ClaudeLimitsParser.parse(data: try fixture("statusline-input-no-limits"), observedAt: observedAt) == nil)
    }

    @Test func parsesSavedLimitsFileUsingItsObservedAt() throws {
        let saved = #"{"observed_at":1796715000,"rate_limits":{"five_hour":{"used_percentage":10.5,"resets_at":1796733705}}}"#
        let limits = try #require(ClaudeLimitsParser.parse(data: Data(saved.utf8), observedAt: observedAt))
        #expect(limits.observedAt == Date(timeIntervalSince1970: 1_796_715_000))
        #expect(limits.fiveHour?.usedPercent == 10.5)
        #expect(limits.weekly == nil)
    }

    @Test func acceptsIsoStringResetsAt() throws {
        let json = #"{"rate_limits":{"seven_day":{"used_percentage":5,"resets_at":"2026-12-08T07:41:41Z"}}}"#
        let limits = try #require(ClaudeLimitsParser.parse(data: Data(json.utf8), observedAt: observedAt))
        #expect(limits.weekly?.resetsAt == Date(timeIntervalSince1970: 1_796_715_701))
        #expect(limits.fiveHour == nil)
    }

    @Test func unknownOrBrokenShapesAreNil() {
        let cases = [
            "",
            "not json",
            "[]",
            #"{"rate_limits":"soon"}"#,
            #"{"rate_limits":{}}"#,
            #"{"rate_limits":{"five_hour":{"used_percentage":"lots","resets_at":1}}}"#,
            #"{"rate_limits":{"five_hour":{"used_percentage":1,"resets_at":"tomorrow"}}}"#,
            #"{"rate_limits":{"daily":{"used_percentage":1,"resets_at":1}}}"#,
        ]
        for json in cases {
            #expect(ClaudeLimitsParser.parse(data: Data(json.utf8), observedAt: observedAt) == nil, "\(json)")
        }
    }
}
