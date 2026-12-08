import Foundation
import Testing
@testable import DashboardCore

struct TimestampParserTests {
    @Test func parsesWithFractionalSeconds() throws {
        let date = try #require(TimestampParser.parse("2026-12-08T07:41:41.748Z"))
        #expect(abs(date.timeIntervalSince1970 - 1_796_715_701.748) < 0.001)
    }

    @Test func parsesWithoutFractionalSeconds() throws {
        let date = try #require(TimestampParser.parse("2026-12-08T07:41:41Z"))
        #expect(date.timeIntervalSince1970 == 1_796_715_701)
    }

    @Test func garbageYieldsNil() {
        #expect(TimestampParser.parse("not a date") == nil)
        #expect(TimestampParser.parse("") == nil)
    }
}
