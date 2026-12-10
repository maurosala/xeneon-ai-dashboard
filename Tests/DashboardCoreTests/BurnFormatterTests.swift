import Testing
@testable import DashboardCore

struct BurnFormatterTests {
    @Test func formatsRates() {
        #expect(BurnFormatter.rate(nil) == "—")
        #expect(BurnFormatter.rate(0) == "0%/h")
        #expect(BurnFormatter.rate(0.42) == "0.4%/h")
        #expect(BurnFormatter.rate(9.96) == "10%/h")
        #expect(BurnFormatter.rate(12.3) == "12%/h")
    }
}
