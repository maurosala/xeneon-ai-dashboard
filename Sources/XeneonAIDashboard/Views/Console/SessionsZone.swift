import SwiftUI
import DashboardCore

/// "SESSIONS ON THIS MAC // 1 WAITING · 1 ERROR · 1 READY · 2 WORKING": requests, the "ERRORS" group (failures of the
/// last `AppConstants.readyPriorityWindow`), ready answers and working sessions, then the collapsible "Inactive and
/// ended (N)" group (open state saved, collapsed by default). Rows keep their identity (`SessionSnapshot.id`) while
/// the list reorders; a tap pins the row in the detail. The row AUTO shows is marked ◉ and brighter like the pinned
/// row, unseen requests tagged NEW. The zone scrolls on its
/// own. With no provider visible it says so instead of showing an empty list. While a quota card filters the list to
/// its provider, the rows and the header counts are that provider's and "ONLY CLAUDE" follows the header.
struct SessionsZone: View {
    let zones: ConsoleZones
    /// The zone's width: a title takes at most `Theme.SessionLine.titleMaxShare` of it.
    let width: CGFloat
    let scale: CGFloat
    /// The wide layout's detail panel already offers "Open Settings".
    var showsSettingsButton = true

    @AppStorage(ConsolePreferencesKeys.inactiveGroupExpanded) private var isInactiveExpanded = false
    @Environment(\.stopsMotion) private var stopsMotion
    @Environment(\.increaseContrast) private var increaseContrast

    private var groups: SessionGroups { zones.groups }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            HStack(spacing: Theme.SessionLine.itemGap * scale) {
                SectionLabel(title: Copy.sessionsZoneTitle, counts: zones.hasNoProviders ? [] : headerCounts, scale: scale)
                // The tag is taller than the heading: it overflows the line, centred on it, instead of pushing the
                // list down while the filter is on.
                if let provider = zones.filter.current { filterTag(provider).fixedSize().frame(height: 0) }
            }
            ZoneScroll {
                VStack(alignment: .leading, spacing: Theme.SessionLine.rowSpacing * scale) {
                    if zones.hasNoProviders {
                        NoProvidersNotice(actions: zones.actions, showsButton: showsSettingsButton, scale: scale)
                    } else if groups.isEmpty {
                        note(zones.filter.current.map(Copy.noProviderSessions) ?? Copy.noSessions)
                    }
                    // One list for the active groups, the ERRORS header among the rows, so a row changing group
                    // keeps its identity.
                    ForEach(ActiveListItem.items(groups)) { item in
                        switch item {
                        case .errorsHeader: ErrorsGroupHeader(scale: scale)
                        case .session(let session): row(session)
                        }
                    }
                    if !groups.inactive.isEmpty {
                        InactiveGroupHeader(
                            count: groups.inactive.count, counts: groups.inactiveCounts,
                            isExpanded: isInactiveExpanded, scale: scale
                        ) {
                            withAnimation(.consoleEvent(stopsMotion: stopsMotion)) { isInactiveExpanded.toggle() }
                        }
                        if isInactiveExpanded { ForEach(groups.inactive) { row($0) } }
                    }
                }
                // Room for the glows that reach outside the cards (followed card, waiting border).
                .padding(.horizontal, Theme.SessionLine.glowInset * scale)
                .padding(.vertical, Theme.SessionLine.glowInsetV * scale)
            }
            .padding(.horizontal, -Theme.SessionLine.glowInset * scale)
            .padding(.vertical, -Theme.SessionLine.glowInsetV * scale)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ session: SessionSnapshot) -> some View {
        Button { zones.actions.pin(session.id) } label: {
            SessionLine(
                session: session, now: zones.now, isPinned: session.id == zones.pinnedID,
                isFollowed: session.id == zones.followedID, isUnseen: zones.unseen.contains(session.id),
                titleMaxWidth: width * Theme.SessionLine.titleMaxShare, scale: scale
            )
        }
        .buttonStyle(.plain)
    }

    /// "ONLY CLAUDE" while a quota card filters the list; a tap clears the filter, like a second tap on the card.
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
            .consoleMono(Theme.SessionLine.metaFont, tracking: Theme.SessionLine.metaTracking, scale: scale)
            .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
    }
}

/// The active part of the list in order: requests, the ERRORS header with the recent errors, ready, working.
private enum ActiveListItem: Identifiable {
    case errorsHeader
    case session(SessionSnapshot)

    /// No session id has this form (ids are "provider:session").
    private static let errorsHeaderID = "#errors-header"

    var id: String {
        switch self {
        case .errorsHeader: Self.errorsHeaderID
        case .session(let session): session.id
        }
    }

    static func items(_ groups: SessionGroups) -> [ActiveListItem] {
        let errors = groups.errors.isEmpty ? [] : [errorsHeader] + groups.errors.map(session)
        return groups.requests.map(session) + errors + (groups.ready + groups.working).map(session)
    }
}

/// "ERRORS": over the sessions that failed in the last `AppConstants.readyPriorityWindow`, in the error colour.
private struct ErrorsGroupHeader: View {
    let scale: CGFloat

    var body: some View {
        Text(Copy.errorsGroup)
            .consoleMono(Theme.Component.sectionFont, tracking: Theme.Component.sectionTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.error)
            .lineLimit(1)
            .padding(.vertical, Theme.SessionLine.groupHeaderPaddingV * scale)
            .accessibilityAddTraits(.isHeader)
    }
}

/// "▸ INACTIVE AND ENDED (3) · 1 ERROR": tapping it opens or closes the group. Errors stay visible (coral) while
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
                Text("\(Copy.disclosure(isExpanded: isExpanded)) \(Copy.inactiveGroup(count))")
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                ForEach(counts, id: \.kind) { item in
                    Text(Copy.sessionCount(item))
                        .foregroundStyle(item.kind == .failed ? Theme.Palette.error : Theme.Palette.unknownState)
                }
                Spacer(minLength: 0)
            }
            .consoleMono(Theme.Component.sectionFont, tracking: Theme.Component.sectionTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.vertical, Theme.SessionLine.groupHeaderPaddingV * scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(Copy.disclosureValue(isExpanded: isExpanded))
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }

    /// "Inactive and ended (3), 1 error": the header's text without the disclosure mark (the label replaces what the
    /// row's texts would read), the counts included.
    private var accessibilityName: String {
        ([Copy.inactiveGroup(count)] + counts.map(Copy.sessionCount)).joined(separator: Copy.accessibilityListSeparator)
    }
}
