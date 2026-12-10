/// The percentage shown for a `LimitDisplay`, shared by the quota cards and the telemetry line; each passes its own
/// words.
public enum LimitValueFormatter {
    /// The telemetry line's segment, the remaining share labelled like the cards' "REMAINING" (Ruling R8): official
    /// "LEFT 38%", estimated "LEFT ~38%", reset since observed `awaitingUpdate`, no data (or no provider) `unavailable`.
    public static func text(
        _ display: LimitDisplay?, remainingLabel: String, estimatedPrefix: String, awaitingUpdate: String, unavailable: String
    ) -> String {
        guard let display else { return unavailable }
        if let value = remaining(display, estimatedPrefix: estimatedPrefix) { return "\(remainingLabel) \(value)" }
        if case .resetSinceObserved = display { return awaitingUpdate }
        return unavailable
    }

    /// Remaining share (the quota cards' "REMAINING"): official "38%", estimated "~38%"; `nil` without a percentage
    /// (reset since observed, no data), where the card shows its own words.
    public static func remaining(_ display: LimitDisplay, estimatedPrefix: String) -> String? {
        guard let remaining = display.remainingPercent else { return nil }
        let value = PercentFormatter.whole(remaining)
        if case .estimated = display { return estimatedPrefix + value }
        return value
    }
}
