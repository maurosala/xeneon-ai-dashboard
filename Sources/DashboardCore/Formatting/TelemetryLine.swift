import Foundation

/// The ticker text: "CLAUDE 5H LEFT 38% // CODEX 5H LEFT 88% // 2 WAITING // 3 WORKING // TOKENS TODAY 4.1M // ANTHROPIC 15:47".
/// An Anthropic read from before today carries its day, like the menu: "ANTHROPIC YESTERDAY 23:59", "ANTHROPIC 30/11 14:07".
public enum TelemetryLine {
    /// `state` is the projected state (`VisibleProjection`); a provider hidden by `visible` gets no segment (the
    /// Anthropic read time belongs to Claude).
    public static func text(state: DashboardState, visible: Set<Provider> = Set(Provider.allCases),
                            anthropicUpdatedAt: Date?, now: Date,
                            calendar: Calendar = .autoupdatingCurrent) -> String {
        var segments: [String] = []
        if visible.contains(.claude) {
            segments.append("\(TelemetryCopy.claude) \(TelemetryCopy.fiveHour) \(limit(state.limits[.claude]?.fiveHour))")
        }
        if visible.contains(.codex) {
            segments.append("\(TelemetryCopy.codex) \(TelemetryCopy.fiveHour) \(limit(state.limits[.codex]?.fiveHour))")
        }
        segments += [
            "\(state.waitingCount) \(TelemetryCopy.waiting)",
            "\(state.workingCount) \(TelemetryCopy.working)",
            "\(TelemetryCopy.tokensToday) \(TokenFormatter.compact(state.todayTotal))",
        ]
        if visible.contains(.claude), let updated = anthropicUpdatedAt {
            let stamp = UsageUpdateStampFormatter.stamp(for: updated, now: now, calendar: calendar)
            segments.append("\(TelemetryCopy.anthropic) \(time(stamp))")
        }
        return segments.joined(separator: TelemetryCopy.separator)
    }

    private static func limit(_ display: LimitDisplay?) -> String {
        LimitValueFormatter.text(display, remainingLabel: TelemetryCopy.remaining, estimatedPrefix: TelemetryCopy.estimatedPrefix,
                                   awaitingUpdate: TelemetryCopy.awaitingUpdate, unavailable: TelemetryCopy.unavailable)
    }

    /// "15:47" today, "YESTERDAY 23:59" yesterday, "30/11 14:07" before.
    private static func time(_ stamp: UsageUpdateStamp) -> String {
        switch stamp.day {
        case .today: stamp.time
        case .yesterday: "\(TelemetryCopy.yesterday) \(stamp.time)"
        case .date(let day): "\(day) \(stamp.time)"
        }
    }
}
