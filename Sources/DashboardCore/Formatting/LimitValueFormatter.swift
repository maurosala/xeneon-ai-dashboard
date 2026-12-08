/// The percentage shown for a `LimitDisplay`, shared by the gauges and the telemetry line; each passes its own
/// words: official "62%", estimated "~42%", reset since observed `awaitingUpdate`, no data (or no provider) `unavailable`.
public enum LimitValueFormatter {
    public static func text(_ display: LimitDisplay?, estimatedPrefix: String, awaitingUpdate: String, unavailable: String) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): estimatedPrefix + PercentFormatter.whole(percent)
        case .resetSinceObserved: awaitingUpdate
        case .unavailable, nil: unavailable
        }
    }
}
