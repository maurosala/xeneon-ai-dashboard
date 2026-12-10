import SwiftUI
import DashboardCore

/// "SESSIONI DI QUESTO MAC // 1 ASPETTA TE · 1 PRONTA · 2 AL LAVORO": requests, ready answers and working sessions,
/// then the collapsible "Inattive e concluse (N)" group (open state saved, collapsed by default). Rows keep their
/// identity (`SessionSnapshot.id`) while the list reorders; a tap pins the row in the detail. The zone scrolls on its
/// own. With no provider visible it says so instead of showing an empty list. While a quota card filters the list to
/// its provider, the rows and the header counts are that provider's and "SOLO CLAUDE" follows the header.
struct SessionsZone: View {
    let zones: ConsoleZones
    /// The zone's width: narrow zones lay rows on two lines.
    let width: CGFloat
    let scale: CGFloat
    /// The wide layout's detail panel already offers "Apri impostazioni".
    var showsSettingsButton = true

    @AppStorage(ConsolePreferencesKeys.inactiveGroupExpanded) private var isInactiveExpanded = false
    @Environment(\.stopsMotion) private var stopsMotion

    private var groups: SessionGroups { zones.groups }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            HStack(spacing: Theme.SessionLine.itemGap * scale) {
                SectionLabel(title: Copy.sessionsZoneTitle, counts: zones.hasNoProviders ? [] : headerCounts, scale: scale)
                if let provider = zones.filter.current { filterTag(provider) }
            }
            ZoneScroll {
                VStack(alignment: .leading, spacing: Theme.SessionLine.rowSpacing * scale) {
                    if zones.hasNoProviders {
                        NoProvidersNotice(actions: zones.actions, showsButton: showsSettingsButton, scale: scale)
                    } else if groups.isEmpty {
                        note(zones.filter.current.map(Copy.noProviderSessions) ?? Copy.noSessions)
                    }
                    ForEach(groups.active) { row($0) }
                    if !groups.inactive.isEmpty {
                        InactiveGroupHeader(
                            count: groups.inactive.count, counts: groups.inactiveCounts,
                            isExpanded: isInactiveExpanded, scale: scale
                        ) {
                            withAnimation(.hudEvent(stopsMotion: stopsMotion)) { isInactiveExpanded.toggle() }
                        }
                        if isInactiveExpanded { ForEach(groups.inactive) { row($0) } }
                    }
                }
                // Room for the pinned row's outline, which sits outside the row.
                .padding(Theme.SessionLine.selectionInset * scale)
            }
            .padding(-Theme.SessionLine.selectionInset * scale)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ session: SessionSnapshot) -> some View {
        Button { zones.actions.pin(session.id) } label: {
            SessionLine(
                session: session, now: zones.now, isPinned: session.id == zones.pinnedID,
                isCompact: width < Theme.SessionLine.singleLineMinWidth * scale,
                titleMaxWidth: width * Theme.SessionLine.titleMaxShare, scale: scale
            )
        }
        .buttonStyle(.plain)
    }

    /// "SOLO CLAUDE" while a quota card filters the list; a tap clears the filter, like a second tap on the card.
    private func filterTag(_ provider: Provider) -> some View {
        Button { zones.filter.toggle(provider) } label: {
            ProviderTag(provider: provider, text: Copy.onlyProvider(provider), scale: scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Copy.showAllSessionsHint)
    }

    private var headerCounts: [LabelCount] {
        groups.headerCounts.map { count in
            let tone: LabelTone = switch count.kind {
            case .waiting: count.value > 0 ? .hot : .plain
            case .ready: .ready
            case .failed: .error
            case .working, .unknown: .plain
            }
            return LabelCount(text: Copy.sessionCount(count), tone: tone)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .hudMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
            .foregroundStyle(Theme.Palette.textMuted)
    }
}

/// "▸ INATTIVE E CONCLUSE (3) · 1 ERRORE": tapping it opens or closes the group. Errors stay visible (coral) while
/// the group is closed.
struct InactiveGroupHeader: View {
    let count: Int
    let counts: [SessionCount]
    let isExpanded: Bool
    let scale: CGFloat
    let onToggle: () -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: Theme.SessionLine.itemGap * scale) {
                Text("\(isExpanded ? Copy.groupExpanded : Copy.groupCollapsed) \(Copy.inactiveGroup(count))")
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                ForEach(counts, id: \.kind) { item in
                    Text(Copy.sessionCount(item))
                        .foregroundStyle(item.kind == .failed ? Theme.Palette.error : Theme.Palette.unknownState)
                }
                Spacer(minLength: 0)
            }
            .hudMono(Theme.FontSize.label, tracking: Theme.Tracking.label, scale: scale)
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.vertical, Theme.SessionLine.groupHeaderPaddingV * scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}
