import Foundation

/// Scales the daily token bars: the tallest day (Claude plus Codex) fills the chart, the others are in proportion.
public enum TokenChartScale {
    public static func heights(for daily: [DailyTokens]) -> [TokenBarHeights] {
        let peak = daily.map(total).max() ?? 0
        return daily.map { entry in
            guard peak > 0 else { return TokenBarHeights(claude: 0, codex: 0) }
            return TokenBarHeights(
                claude: Double(max(entry.byProvider[.claude] ?? 0, 0)) / Double(peak),
                codex: Double(max(entry.byProvider[.codex] ?? 0, 0)) / Double(peak)
            )
        }
    }

    private static func total(_ entry: DailyTokens) -> Int {
        entry.byProvider.values.reduce(0) { $0 + max($1, 0) }
    }
}
