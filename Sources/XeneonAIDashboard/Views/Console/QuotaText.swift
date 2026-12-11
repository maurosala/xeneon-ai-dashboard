import Foundation
import DashboardCore

/// Words of a quota card for each `LimitDisplay`, from `Copy` (rules in Core: `LimitValueFormatter`,
/// `QuotaFreshnessFormatter`).
enum QuotaText {
    /// "38%", "~38%"; `nil` without a percentage.
    static func remaining(_ display: LimitDisplay) -> String? {
        LimitValueFormatter.remaining(display, estimatedPrefix: Copy.approximatePrefix)
    }

    /// Where the value goes in the secondary row: the remaining share, "awaiting update" after a passed
    /// reset, "—" without data.
    static func value(_ display: LimitDisplay) -> String {
        if let remaining = remaining(display) { return remaining }
        if case .resetSinceObserved = display { return Copy.awaitingUpdate }
        return Copy.missingValue
    }

    /// "resets in 1h 48m"; "not yet used" for a window that has not started; "No limit on this plan" for a window
    /// the plan does not have; "Not available" without data;
    /// `nil` after a passed reset (the value says it).
    static func reset(_ display: LimitDisplay, now: Date) -> String? {
        switch display {
        case .official(_, let resetsAt), .estimated(_, let resetsAt):
            Copy.resetIn(DurationFormatter.short(resetsAt.timeIntervalSince(now)))
        case .notYetUsed: Copy.notYetUsed
        case .resetSinceObserved: nil
        case .notOffered: Copy.noLimitOnPlan
        case .unavailable: Copy.notAvailable
        }
    }

    /// What a group row adds after its value: "not yet used" for a window that has not started, else nothing
    /// (a group row shows no reset).
    static func groupNote(_ display: LimitDisplay) -> String? {
        if case .notYetUsed = display { return Copy.notYetUsed }
        return nil
    }

    /// When the reading was taken, at the card's top right: "14:47", "yesterday 23:40", "30/11 14:07"; `nil` without one.
    static func stamp(_ display: ProviderLimitDisplay, now: Date) -> String? {
        display.observedAt.map { QuotaFreshnessFormatter.stamp(observedAt: $0, now: now) }
    }
}
