import Foundation
import Testing
@testable import DashboardCore

struct AnthropicUsageParserTests {
    private let observedAt = Date(timeIntervalSince1970: 1_796_736_945)

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func parse(_ json: String) -> ProviderLimits? {
        AnthropicUsageParser.parse(data: Data(json.utf8), observedAt: observedAt)
    }

    @Test func parsesBothWindowsFromRealShape() throws {
        let limits = try #require(AnthropicUsageParser.parse(data: try fixture("anthropic-usage"), observedAt: observedAt))
        let fiveHourReset = try #require(limits.fiveHour?.resetsAt)
        let expected = ISO8601DateFormatter().date(from: "2026-12-08T17:30:00Z")!.addingTimeInterval(0.357648)
        #expect(limits.provider == .claude)
        #expect(limits.observedAt == observedAt)
        #expect(limits.fiveHour?.usedPercent == 18)
        #expect(limits.fiveHour?.windowMinutes == 300)
        #expect(abs(fiveHourReset.timeIntervalSince(expected)) < 0.001)
        #expect(limits.weekly?.usedPercent == 32)
        #expect(limits.weekly?.windowMinutes == 10080)
    }

    @Test func nullWindowIsNilOtherStillParsed() throws {
        let limits = try #require(parse(#"{"five_hour":null,"seven_day":{"utilization":7,"resets_at":"2026-12-09T00:00:00+00:00"}}"#))
        #expect(limits.fiveHour == nil)
        #expect(limits.weekly?.usedPercent == 7)
    }

    @Test func resetsAtWithoutFractionParses() throws {
        let limits = try #require(parse(#"{"seven_day":{"utilization":7,"resets_at":"2026-12-09T00:00:00+00:00"}}"#))
        #expect(limits.weekly?.resetsAt == ISO8601DateFormatter().date(from: "2026-12-09T00:00:00Z"))
    }

    @Test func bothMissingGivesNil() {
        #expect(parse("{}") == nil)
        #expect(parse(#"{"five_hour":null,"seven_day":null}"#) == nil)
    }

    @Test func notJSONGivesNil() {
        #expect(parse("not json") == nil)
        #expect(parse("[1,2]") == nil)
    }

    @Test func booleanUtilizationRejected() throws {
        let limits = try #require(parse(#"{"five_hour":{"utilization":true,"resets_at":"2026-12-08T17:30:00+00:00"},"seven_day":{"utilization":3,"resets_at":"2026-12-09T00:00:00+00:00"}}"#))
        #expect(limits.fiveHour == nil)
        #expect(limits.weekly?.usedPercent == 3)
    }

    @Test func missingResetsAtRejectsThatWindow() {
        #expect(parse(#"{"five_hour":{"utilization":3}}"#) == nil)
    }
}
