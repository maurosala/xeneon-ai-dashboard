import SwiftUI
import DashboardCore

/// One Activity Stream line: "14:05  CLAUDE  xeneon-dashboard  Needs approval · Bash" (`ActivityLine.row`). The
/// title is the session's while it still exists, else the event's project; the phrase takes the colour of the state
/// entered. A secondary line (a tool change while working) is dimmed.
struct ActivityRow: View {
    let event: ActivityEvent
    /// The session the event belongs to, while it still exists.
    let session: SessionSnapshot?
    let now: Date
    /// Longest the title may grow before truncating, so the phrase keeps room.
    let titleMaxWidth: CGFloat
    let scale: CGFloat

    var body: some View {
        let line = ActivityLine.row(event, now: now)
        HStack(spacing: Theme.Activity.itemGap * scale) {
            Text(line.time)
                .hudMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                .monospacedDigit()
                .foregroundStyle(Theme.Palette.textMuted)
                .frame(minWidth: Theme.Activity.timeMinWidth * scale, alignment: .leading)
                .fixedSize()
            ProviderTag(provider: event.provider, text: line.provider, scale: scale)
                .frame(minWidth: Theme.Activity.providerMinWidth * scale, alignment: .leading)
            if !title.isEmpty {
                Text(title)
                    .hudDisplay(Theme.Activity.titleFont, tracking: Theme.Activity.titleTracking, scale: scale)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(maxWidth: titleMaxWidth, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }
            Text(line.text)
                .hudMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                .foregroundStyle(Theme.Palette.activity(event.kind))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1)
        .padding(.vertical, Theme.Activity.rowPaddingV * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(event.isPrimary ? 1 : Theme.Opacity.secondary)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var title: String { session?.title ?? event.project }
}
