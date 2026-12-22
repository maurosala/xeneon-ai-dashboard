import Foundation

/// The text of the Activity Stream: the ticker (an event log) and one row per event. Privacy: only the time, the
/// provider, enum labels and tool names reach the text.
public enum ActivityLine {
    /// The primary events, newest first, at most `AppConstants.tickerEventCount`, each "14:05 // CLAUDE NEEDS YOU",
    /// joined by the separator. Without any, the live counts: "2 WORKING // 1 NEEDS YOU // 3 READY". `events` is
    /// newest first (`DashboardState.activity`); `state` gives the counts. The text of `tickerItems`, for VoiceOver.
    public static func ticker(events: [ActivityEvent], state: DashboardState, readyCount: Int? = nil, now: Date, calendar: Calendar) -> String {
        tickerItems(events: events, state: state, readyCount: readyCount, now: now, calendar: calendar)
            .map(text)
            .joined(separator: TelemetryCopy.separator)
    }

    /// The ticker's items, each with the tone of the state its event entered. Without a primary event, one item per
    /// live count (working, needs you, ready), without time and provider.
    public static func tickerItems(
        events: [ActivityEvent], state: DashboardState, readyCount: Int? = nil, now: Date, calendar: Calendar
    ) -> [TickerItem] {
        let items = events.lazy.filter(\.isPrimary).prefix(AppConstants.tickerEventCount).map {
            TickerItem(
                time: time($0.at, now: now, calendar: calendar), provider: TelemetryCopy.provider($0.provider),
                word: tickerWord($0.kind), tone: tickerTone($0.kind)
            )
        }
        return items.isEmpty ? counts(state, readyCount: readyCount ?? state.readyCount) : Array(items)
    }

    /// One Activity Stream row: the time, the provider and the phrase ("Needs approval", "Using Read").
    public static func row(
        _ event: ActivityEvent, now: Date = .now, calendar: Calendar = .autoupdatingCurrent
    ) -> (time: String, provider: String, text: String) {
        (time(event.at, now: now, calendar: calendar), TelemetryCopy.provider(event.provider), text(event.kind))
    }

    // MARK: Words

    private static func counts(_ state: DashboardState, readyCount: Int) -> [TickerItem] {
        [
            count(state.workingCount, TelemetryCopy.working, tone: .working),
            count(state.waitingCount, TelemetryCopy.needsYou, tone: .needsYou),
            count(readyCount, TelemetryCopy.ready, tone: .ready),
        ]
    }

    private static func count(_ value: Int, _ word: String, tone: TickerTone) -> TickerItem {
        TickerItem(time: nil, provider: nil, word: "\(value) \(word)", tone: tone)
    }

    /// "14:05 // CLAUDE NEEDS YOU"; a count alone.
    private static func text(_ item: TickerItem) -> String {
        item.time.map { "\($0)\(TelemetryCopy.separator)\(item.label)" } ?? item.label
    }

    private static func tickerTone(_ kind: ActivityKind) -> TickerTone {
        switch kind {
        case .needsApproval, .needsAnswer: .needsYou
        case .answerReady: .ready
        case .startedWorking, .toolChanged: .working
        case .failed: .error
        case .idle, .ended: .quiet
        }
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
