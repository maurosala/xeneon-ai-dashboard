/// The percentage shown for a `LimitDisplay`, shared by the gauges and the telemetry line; each passes its own
/// words: official "62%", estimated "~42%", reset since observed "~0%", no data (or no provider) `unavailable`.
public enum LimitValueFormatter {
    public static func text(_ display: LimitDisplay?, estimatedPrefix: String, unavailable: String) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): estimatedPrefix + PercentFormatter.whole(percent)
        case .resetSinceObserved: estimatedPrefix + PercentFormatter.whole(0)
        case .unavailable, nil: unavailable
        }
    }
}
