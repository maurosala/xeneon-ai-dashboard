import SwiftUI
import DashboardCore

/// "— RECENT ACTIVITY ▾" under the session list (design §3): the projected `DashboardState.activity`, newest first,
/// in its own scroll; "No activity yet" before the first event. A tap on a row pins its session while the session
/// still exists; the row of a session gone is inert. The header opens and closes the stream like "Inactive and
/// ended". It opens by default only where `opensByDefault` (the wide layout with `Theme.Activity.minimumHeight` of
/// room), and only there the user's choice is saved (`ConsolePreferencesKeys.activityExpanded`); elsewhere (medium,
/// narrow, too little room) it starts collapsed every time and a tap holds for as long as the layout lasts.
struct ActivityZone: View {
    let zones: ConsoleZones
    /// The zone's width: the row titles take at most `Theme.Activity.titleMaxShare` of it.
    let width: CGFloat
    let opensByDefault: Bool
    /// The open stream's height, header included (`ActivityRoom.height`).
    let height: CGFloat
    let scale: CGFloat

    @AppStorage(ConsolePreferencesKeys.activityExpanded) private var savedExpansion: Bool?
    @State private var localExpansion: Bool?
    @Environment(\.stopsMotion) private var stopsMotion

    private var isExpanded: Bool {
        opensByDefault ? savedExpansion ?? true : localExpansion ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            ActivityHeader(isExpanded: isExpanded, scale: scale) {
                withAnimation(.hudEvent(stopsMotion: stopsMotion)) { toggle() }
            }
            if isExpanded { rows }
        }
        .frame(height: isExpanded ? height : nil, alignment: .top)
    }

    private var rows: some View {
        let sessions = Dictionary(zones.state.sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ZoneScroll {
            LazyVStack(alignment: .leading, spacing: Theme.Activity.rowSpacing * scale) {
                if zones.state.activity.isEmpty {
                    Text(Copy.noActivity)
                        .hudMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                        .foregroundStyle(Theme.Palette.textMuted)
                }
                ForEach(zones.state.activity) { event in
                    row(event, session: sessions[event.sessionKey])
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .eventAnimation(value: zones.state.activity.first?.id)
        }
    }

    @ViewBuilder
    private func row(_ event: ActivityEvent, session: SessionSnapshot?) -> some View {
        let line = ActivityRow(
            event: event, session: session, now: zones.now,
            titleMaxWidth: width * Theme.Activity.titleMaxShare, scale: scale
        )
        if let session {
            Button { zones.actions.pinSession(session.id) } label: { line }
                .buttonStyle(.plain)
                .accessibilityHint(Copy.showSessionHint)
        } else {
            line
        }
    }

    private func toggle() {
        if opensByDefault {
            savedExpansion = !isExpanded
        } else {
            localExpansion = !isExpanded
        }
    }
}

/// "— RECENT ACTIVITY ▾": the section label and the disclosure mark of "Inactive and ended"; a tap opens or closes
/// the stream.
private struct ActivityHeader: View {
    let isExpanded: Bool
    let scale: CGFloat
    let onToggle: () -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: Theme.Activity.disclosureGap * scale) {
                SectionLabel(Copy.recentActivity, scale: scale)
                Text(Copy.disclosure(isExpanded: isExpanded))
                    .hudMono(Theme.FontSize.label, tracking: Theme.Tracking.label, scale: scale)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isExpanded ? [.isHeader, .isSelected] : .isHeader)
    }
}

/// The room the center column leaves the Activity Stream: its height above `Theme.Activity.sessionsReserve` (the
/// session list's share). Below `minimumHeight` the stream does not open by default; opened anyway, it takes
/// `minimumHeight` (never more than the column), and never more than `maximumHeight`.
struct ActivityRoom {
    let columnHeight: CGFloat
    let scale: CGFloat

    private var free: CGFloat {
        columnHeight - (Theme.Activity.sessionsReserve + Theme.Activity.zoneGap) * scale
    }

    /// Enough room for the stream to open by default.
    var fits: Bool { free >= Theme.Activity.minimumHeight * scale }

    /// The open stream's height, header included.
    var height: CGFloat {
        let wanted = min(max(free, Theme.Activity.minimumHeight * scale), Theme.Activity.maximumHeight * scale)
        return max(min(wanted, columnHeight), 0)
    }
}
