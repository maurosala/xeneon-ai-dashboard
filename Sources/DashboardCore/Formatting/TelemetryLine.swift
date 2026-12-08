import Foundation

/// The ticker text: "CLAUDE 5H 62% // CODEX 5H 12% // 2 IN ATTESA // 3 AL LAVORO // TOKEN OGGI 4,1M // ANTHROPIC 15:47".
/// An Anthropic read from before today carries its day, like the menu: "ANTHROPIC IERI 23:59", "ANTHROPIC 30/11 14:07".
public enum TelemetryLine {
    public static func text(state: DashboardState, anthropicUpdatedAt: Date?, now: Date,
                            calendar: Calendar = .autoupdatingCurrent) -> String {
        var segments = [
            "\(TelemetryCopy.claude) \(TelemetryCopy.fiveHour) \(limit(state.limits[.claude]?.fiveHour))",
            "\(TelemetryCopy.codex) \(TelemetryCopy.fiveHour) \(limit(state.limits[.codex]?.fiveHour))",
            "\(state.waitingCount) \(TelemetryCopy.waiting)",
            "\(state.workingCount) \(TelemetryCopy.working)",
            "\(TelemetryCopy.tokensToday) \(TokenFormatter.compact(state.todayTotal))",
        ]
        if let updated = anthropicUpdatedAt {
            let stamp = UsageUpdateStampFormatter.stamp(for: updated, now: now, calendar: calendar)
            segments.append("\(TelemetryCopy.anthropic) \(time(stamp))")
        }
        return segments.joined(separator: TelemetryCopy.separator)
    }

    private static func limit(_ display: LimitDisplay?) -> String {
        LimitValueFormatter.text(display, estimatedPrefix: TelemetryCopy.estimatedPrefix,
                                   awaitingUpdate: TelemetryCopy.awaitingUpdate, unavailable: TelemetryCopy.unavailable)
    }

    /// "15:47" today, "IERI 23:59" yesterday, "30/11 14:07" before.
    private static func time(_ stamp: UsageUpdateStamp) -> String {
        switch stamp.day {
        case .today: stamp.time
        case .yesterday: "\(TelemetryCopy.yesterday) \(stamp.time)"
        case .date(let day): "\(day) \(stamp.time)"
        }
    }
}
