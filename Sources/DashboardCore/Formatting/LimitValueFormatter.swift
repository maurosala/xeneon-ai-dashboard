/// The percentage shown for a `LimitDisplay`, shared by the quota cards and the telemetry line; each passes its own
/// words.
public enum LimitValueFormatter {
    /// Used share: official "62%", estimated "~42%", reset since observed `awaitingUpdate`, no data (or no provider)
    /// `unavailable` (the telemetry line).
    public static func text(_ display: LimitDisplay?, estimatedPrefix: String, awaitingUpdate: String, unavailable: String) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): estimatedPrefix + PercentFormatter.whole(percent)
        case .resetSinceObserved: awaitingUpdate
        case .unavailable, nil: unavailable
        }
    }

    /// Remaining share (the quota cards' "RESIDUO"): official "38%", estimated "~38%"; `nil` without a percentage
    /// (reset since observed, no data), where the card shows its own words.
    public static func remaining(_ display: LimitDisplay, estimatedPrefix: String) -> String? {
        guard let remaining = display.remainingPercent else { return nil }
        let value = PercentFormatter.whole(remaining)
        if case .estimated = display { return estimatedPrefix + value }
        return value
    }
}
