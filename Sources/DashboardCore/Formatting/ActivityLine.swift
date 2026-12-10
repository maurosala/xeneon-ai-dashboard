import Foundation

/// The text of the Activity Stream: the ticker (an event log) and one row per event. Privacy: only the time, the
/// provider, enum labels and tool names reach the text.
public enum ActivityLine {
    /// The primary events, newest first, at most `AppConstants.tickerEventCount`, each "14:05 // CLAUDE NEEDS YOU",
    /// joined by the separator. Without any, the live counts: "2 WORKING // 1 NEEDS YOU // 3 READY". `events` is
    /// newest first (`DashboardState.activity`); `state` gives the counts.
    public static func ticker(events: [ActivityEvent], state: DashboardState, now: Date, calendar: Calendar) -> String {
        let items = events.lazy.filter(\.isPrimary).prefix(AppConstants.tickerEventCount).map {
            "\(time($0.at, now: now, calendar: calendar))\(TelemetryCopy.separator)"
                + "\(TelemetryCopy.provider($0.provider)) \(tickerWord($0.kind))"
        }
        guard !items.isEmpty else { return counts(state) }
        return items.joined(separator: TelemetryCopy.separator)
    }

    /// One Activity Stream row: the time, the provider and the phrase ("Needs approval", "Using Read").
    public static func row(
        _ event: ActivityEvent, now: Date = .now, calendar: Calendar = .autoupdatingCurrent
    ) -> (time: String, provider: String, text: String) {
        (time(event.at, now: now, calendar: calendar), TelemetryCopy.provider(event.provider), text(event.kind))
    }

    // MARK: Words

    private static func counts(_ state: DashboardState) -> String {
        [
            "\(state.workingCount) \(TelemetryCopy.working)",
            "\(state.waitingCount) \(TelemetryCopy.needsYou)",
            "\(state.readyCount) \(TelemetryCopy.ready)",
        ].joined(separator: TelemetryCopy.separator)
    }

    private static func tickerWord(_ kind: ActivityKind) -> String {
        switch kind {
        case .needsApproval, .needsAnswer: TelemetryCopy.needsYou
        case .answerReady: TelemetryCopy.answerReady
        case .startedWorking, .toolChanged: TelemetryCopy.working
        case .failed: TelemetryCopy.error
        case .idle: TelemetryCopy.idle
        case .ended: TelemetryCopy.ended
        }
    }

    private static func text(_ kind: ActivityKind) -> String {
        switch kind {
        case .needsApproval(.plan, _): ActivityCopy.proposesPlan
        case .needsApproval(_, let tool):
            tool.map { "\(ActivityCopy.needsApproval)\(ActivityCopy.detailSeparator)\($0)" } ?? ActivityCopy.needsApproval
        case .needsAnswer: ActivityCopy.needsAnswer
        case .answerReady: ActivityCopy.answerReady
        case .startedWorking: ActivityCopy.working
        case .toolChanged(let tool): "\(ActivityCopy.usingPrefix) \(tool)"
        case .failed(let failure):
            failure.map { "\(ActivityCopy.error)\(ActivityCopy.detailSeparator)\(ActivityCopy.stopFailure($0))" }
                ?? ActivityCopy.error
        case .idle: ActivityCopy.idle
        case .ended: ActivityCopy.ended
        }
    }

    /// "15:47" today, "YESTERDAY 23:59" yesterday, "30/11 14:07" before.
    private static func time(_ date: Date, now: Date, calendar: Calendar) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: date, now: now, calendar: calendar)
        switch stamp.day {
        case .today: return stamp.time
        case .yesterday: return "\(TelemetryCopy.yesterday) \(stamp.time)"
        case .date(let day): return "\(day) \(stamp.time)"
        }
    }
}
