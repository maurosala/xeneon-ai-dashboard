import Foundation
import Testing
@testable import DashboardCore

private let day = Date(timeIntervalSince1970: 0)

@Test func tallestDayFillsTheChartAndOthersAreProportional() {
    let heights = TokenChartScale.heights(for: [
        DailyTokens(day: day, byProvider: [.claude: 300, .codex: 100]),
        DailyTokens(day: day, byProvider: [.claude: 100]),
        DailyTokens(day: day, byProvider: [.codex: 200]),
    ])
    #expect(heights == [
        TokenBarHeights(claude: 0.75, codex: 0.25),
        TokenBarHeights(claude: 0.25, codex: 0),
        TokenBarHeights(claude: 0, codex: 0.5),
    ])
}

@Test func chartWithoutTokensHasFlatBars() {
    let heights = TokenChartScale.heights(for: [DailyTokens(day: day, byProvider: [:])])
    #expect(heights == [TokenBarHeights(claude: 0, codex: 0)])
    #expect(TokenChartScale.heights(for: []).isEmpty)
}
