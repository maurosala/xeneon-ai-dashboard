import SwiftUI
import DashboardCore

/// One Activity Stream line: "14:05  CLAUDE  xeneon-dashboard  Needs approval · Bash" (`ActivityLine.row`). The
/// title follows the session list's rule (`ActivityEvent.title(session:)`); the phrase takes the colour of the state
/// entered. A secondary line (a tool change while working) is dimmed, less so under "Aumenta contrasto". In a
/// session's own detail (`showsSession` off) the row is the time and the phrase: the detail's title names the session.
struct ActivityRow: View {
    let event: ActivityEvent
    /// The session the event belongs to, while it still exists.
    let session: SessionSnapshot?
    let now: Date
    /// Longest the title may grow before truncating, so the phrase keeps room; `nil` without a title
    /// (`showsSession` off).
    var titleMaxWidth: CGFloat?
    var showsSession = true
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let line = ActivityLine.row(event, now: now)
        HStack(spacing: Theme.Activity.itemGap * scale) {
            Text(line.time)
                .consoleMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                .monospacedDigit()
                .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                .frame(minWidth: Theme.Activity.timeMinWidth * scale, alignment: .leading)
                .fixedSize()
            if showsSession {
                ProviderTag(provider: event.provider, text: line.provider, scale: scale)
                    .frame(minWidth: Theme.Activity.providerMinWidth * scale, alignment: .leading)
                Text(event.title(session: session))
                    .consoleDisplay(Theme.Activity.titleFont, tracking: Theme.Activity.titleTracking, scale: scale)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(maxWidth: titleMaxWidth, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }
            Text(line.text)
                .consoleMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                .foregroundStyle(Theme.Palette.activity(event.kind))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1)
        .padding(.vertical, Theme.Activity.rowPaddingV * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(opacity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var opacity: Double {
        guard !event.isPrimary else { return 1 }
        return increaseContrast ? Theme.Opacity.secondaryHighContrast : Theme.Opacity.secondary
    }
}

/// A stream row that pins its session in the detail on tap while the session exists (the Activity Stream, the
/// overview); the row of a session gone is inert.
struct PinnableActivityRow: View {
    let event: ActivityEvent
    let session: SessionSnapshot?
    let now: Date
    let titleMaxWidth: CGFloat
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        let line = ActivityRow(event: event, session: session, now: now, titleMaxWidth: titleMaxWidth, scale: scale)
        if let session {
            Button { actions.pinSession(session.id) } label: { line }
                .buttonStyle(.plain)
                .accessibilityHint(Copy.showSessionHint)
        } else {
            line
        }
    }
}

/// "RECENT ACTIVITY" in the detail (design §4), on its own console card: the latest
/// `AppConstants.detailRecentEventCount` events, newest first, "No activity yet" without any. The overview's rows name
/// their session and pin it on tap (`namesSessions`); a session's own rows are the time and the phrase.
struct DetailRecentActivity: View {
    let events: [ActivityEvent]
    /// The projected sessions, for the rows' titles and taps.
    let sessions: [SessionSnapshot]
    let namesSessions: Bool
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let byID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        DetailSectionCard(scale: scale) { rows(byID) }
    }

    private func rows(_ byID: [SessionSnapshot.ID: SessionSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factLabelGap * scale) {
            DetailFactLabel(text: Copy.recentActivity, scale: scale)
            if events.isEmpty {
                Text(Copy.noActivity)
                    .consoleMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
            }
            VStack(alignment: .leading, spacing: Theme.Activity.rowSpacing * scale) {
                ForEach(events) { event in
                    if namesSessions {
                        PinnableActivityRow(
                            event: event, session: byID[event.sessionKey], now: now,
                            titleMaxWidth: Theme.Detail.activityTitleMaxWidth * scale, actions: actions, scale: scale
                        )
                    } else {
                        ActivityRow(
                            event: event, session: byID[event.sessionKey], now: now, showsSession: false,
                            scale: scale
                        )
                    }
                }
            }
        }
    }
}
