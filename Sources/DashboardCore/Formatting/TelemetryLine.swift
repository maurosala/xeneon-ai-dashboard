import Foundation

/// The ticker text: "CLAUDE 5H 62% // CODEX 5H 12% // 2 IN ATTESA // 3 AL LAVORO // TOKEN OGGI 4,1M // ANTHROPIC 15:47".
public enum TelemetryLine {
    public static func text(state: DashboardState, anthropicUpdatedAt: Date?, now: Date) -> String {
        var segments = [
            "\(TelemetryCopy.claude) \(TelemetryCopy.fiveHour) \(limit(state.limits[.claude]?.fiveHour))",
            "\(TelemetryCopy.codex) \(TelemetryCopy.fiveHour) \(limit(state.limits[.codex]?.fiveHour))",
            "\(state.waitingCount) \(TelemetryCopy.waiting)",
            "\(state.workingCount) \(TelemetryCopy.working)",
            "\(TelemetryCopy.tokensToday) \(TokenFormatter.compact(state.todayTotal))",
        ]
        if let updated = anthropicUpdatedAt {
            segments.append("\(TelemetryCopy.anthropic) \(UsageUpdateStampFormatter.stamp(for: updated, now: now).time)")
        }
        return segments.joined(separator: TelemetryCopy.separator)
    }

    /// Official → "62%"; estimated or reset since observed → "~42%" / "~0%"; no data → "N/D".
    private static func limit(_ display: LimitDisplay?) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): TelemetryCopy.estimatedPrefix + PercentFormatter.whole(percent)
        case .resetSinceObserved: TelemetryCopy.estimatedPrefix + PercentFormatter.whole(0)
        case .unavailable, nil: TelemetryCopy.unavailable
        }
    }
}
