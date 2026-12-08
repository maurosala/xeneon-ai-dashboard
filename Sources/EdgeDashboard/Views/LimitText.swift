import Foundation
import DashboardCore

/// Text of a limit gauge for each `LimitDisplay`: official "62%", "~42%" when observed long ago, "~0%" after a
/// reset, "n/d" without data (with the recent tokens instead of the reset time).
enum LimitText {
    /// Ring center and weekly percentage.
    static func value(_ display: LimitDisplay) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): Copy.approximate(PercentFormatter.whole(percent))
        case .resetSinceObserved: Copy.approxZero
        case .unavailable: Copy.unavailable
        }
    }

    /// Line under the provider name: when the 5h window resets, or the recent tokens without data.
    static func fiveHourMeta(_ display: LimitDisplay, now: Date) -> String {
        switch display {
        case .official(_, let resetsAt), .estimated(_, let resetsAt):
            Copy.resetIn(DurationFormatter.short(resetsAt.timeIntervalSince(now)))
        case .resetSinceObserved: Copy.resetDone
        case .unavailable(let tokens): Copy.recentFiveHourTokens(TokenFormatter.compact(tokens))
        }
    }

    /// Extra line under the weekly bar, only without data: the recent weekly tokens.
    static func weeklyNote(_ display: LimitDisplay) -> String? {
        guard case .unavailable(let tokens) = display else { return nil }
        return Copy.recentWeekTokens(TokenFormatter.compact(tokens))
    }
}
