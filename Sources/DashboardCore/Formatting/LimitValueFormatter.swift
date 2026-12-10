/// The percentage shown for a `LimitDisplay`, used by the quota cards, which pass their own words.
public enum LimitValueFormatter {
    /// Remaining share (the quota cards' "REMAINING"): official "38%", estimated "~38%"; `nil` without a percentage
    /// (reset since observed, no data), where the card shows its own words.
    public static func remaining(_ display: LimitDisplay, estimatedPrefix: String) -> String? {
        guard let remaining = display.remainingPercent else { return nil }
        let value = PercentFormatter.whole(remaining)
        if case .estimated = display { return estimatedPrefix + value }
        return value
    }
}
