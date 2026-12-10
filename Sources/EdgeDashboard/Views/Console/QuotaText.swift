import Foundation
import DashboardCore

/// Words of a quota card for each `LimitDisplay`, from `Copy` (rules in Core: `LimitValueFormatter`,
/// `QuotaFreshnessFormatter`).
enum QuotaText {
    /// "38%", "~38%"; `nil` without a percentage.
    static func remaining(_ display: LimitDisplay) -> String? {
        LimitValueFormatter.remaining(display, estimatedPrefix: Copy.approximatePrefix)
    }

    /// Where the value goes in the secondary row: the remaining share, "in attesa di aggiornamento" after a passed
    /// reset, "—" without data.
    static func value(_ display: LimitDisplay) -> String {
        if let remaining = remaining(display) { return remaining }
        if case .resetSinceObserved = display { return Copy.awaitingUpdate }
        return Copy.missingValue
    }

    /// "reset tra 1h 48m"; "non ancora usata" for a window that has not started; "Non disponibile" without data;
    /// `nil` after a passed reset (the value says it).
    static func reset(_ display: LimitDisplay, now: Date) -> String? {
        switch display {
        case .official(_, let resetsAt), .estimated(_, let resetsAt):
            Copy.resetIn(DurationFormatter.short(resetsAt.timeIntervalSince(now)))
        case .notYetUsed: Copy.notYetUsed
        case .resetSinceObserved: nil
        case .unavailable: Copy.notAvailable
        }
    }

    /// What a group row adds after its value: "non ancora usata" for a window that has not started, else nothing
    /// (a group row shows no reset).
    static func groupNote(_ display: LimitDisplay) -> String? {
        if case .notYetUsed = display { return Copy.notYetUsed }
        return nil
    }

    /// "rilevata dalle sessioni" + "letta alle 14:47"; "nessuna lettura" without any reading.
    static func source(_ display: ProviderLimitDisplay, now: Date) -> (source: String, freshness: String?) {
        guard let observedAt = display.observedAt else { return (Copy.noReading, nil) }
        return (Copy.quotaSource(display.source), QuotaFreshnessFormatter.text(observedAt: observedAt, now: now))
    }
}
