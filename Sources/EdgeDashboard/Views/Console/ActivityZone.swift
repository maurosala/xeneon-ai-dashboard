import SwiftUI
import DashboardCore

/// "— RECENT ACTIVITY ▾" under the session list (design §3): the projected `DashboardState.activity`, newest first,
/// in its own scroll; "No activity yet" before the first event. A tap on a row pins its session while the session
/// still exists; the row of a session gone is inert. The header opens and closes the stream like "Inactive and
/// ended", saving the choice (`ConsolePreferencesKeys.activityExpanded`) for every layout.
///
/// Whether it is open is the column's call (`SessionsColumnLayout`, `ActivityRoom`), made while laying out: it
/// proposes the open stream's height, or the header's for a collapsed one. The zone shows the open stream when that
/// proposal holds its header and one row (`Theme.Activity.openMinimum`), else the header alone.
struct ActivityZone: View {
    let zones: ConsoleZones
    /// The zone's width: the row titles take at most `Theme.Activity.titleMaxShare` of it.
    let width: CGFloat
    let scale: CGFloat

    @AppStorage(ConsolePreferencesKeys.activityExpanded) private var savedExpansion: Bool?
    @Environment(\.stopsMotion) private var stopsMotion
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
                ActivityHeader(isExpanded: true, scale: scale) { save(false) }
                rows
            }
            .frame(
                minHeight: Theme.Activity.openMinimum * scale, idealHeight: Theme.Activity.openMinimum * scale,
                maxHeight: .infinity, alignment: .top
            )
            ActivityHeader(isExpanded: false, scale: scale) { save(true) }
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rows: some View {
        let sessions = Dictionary(zones.state.sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ZoneScroll {
            LazyVStack(alignment: .leading, spacing: Theme.Activity.rowSpacing * scale) {
                if zones.state.activity.isEmpty {
                    Text(Copy.noActivity)
                        .consoleMono(Theme.Activity.rowFont, tracking: Theme.Activity.rowTracking, scale: scale)
                        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                }
                ForEach(zones.state.activity) { event in
                    row(event, session: sessions[event.sessionKey])
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .eventAnimation(value: zones.state.activity.first?.id)
        }
    }

    private func row(_ event: ActivityEvent, session: SessionSnapshot?) -> some View {
        PinnableActivityRow(
            event: event, session: session, now: zones.now, titleMaxWidth: width * Theme.Activity.titleMaxShare,
            actions: zones.actions, scale: scale
        )
    }

    private func save(_ isExpanded: Bool) {
        withAnimation(.consoleEvent(stopsMotion: stopsMotion)) { savedExpansion = isExpanded }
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
                    .consoleMono(Theme.Component.sectionFont, tracking: Theme.Component.sectionTracking, scale: scale, weight: .bold)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.recentActivity)
        .accessibilityValue(Copy.disclosureValue(isExpanded: isExpanded))
        .accessibilityAddTraits(isExpanded ? [.isHeader, .isSelected] : .isHeader)
    }
}
