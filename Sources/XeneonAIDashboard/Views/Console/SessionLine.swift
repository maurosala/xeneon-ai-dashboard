import SwiftUI
import DashboardCore

/// One session as a console card of two lines: a status dot and the title, then the provider tag, NEW, state and last
/// tool; the age and the followed marker ◉ on the right of the first line. The dot pulses while the session waits or
/// works (Live only), a waiting card also has a soft border glow. The card takes the provider colour for its border; the
/// pinned row and the row AUTO shows are "followed": brighter, with a full-colour border and a glow. Idle rows are
/// dimmed. A change of state is animated (0.2 s); a request that just arrived glows once.
struct SessionLine: View {
    let session: SessionSnapshot
    let now: Date
    let isPinned: Bool
    /// The session AUTO shows in the detail.
    var isFollowed = false
    /// A request the user has not seen yet (`ConsoleZones.unseen`).
    var isUnseen = false
    /// Longest the title may grow before truncating, so the age keeps room.
    let titleMaxWidth: CGFloat
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    private var kind: SessionStatusKind { session.state.statusKind }
    private var stateColor: Color { Theme.Palette.sessionState(kind) }
    private var providerColor: Color { Theme.Palette.provider(session.provider) }
    private var gap: CGFloat { Theme.SessionLine.itemGap * scale }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.SessionLine.lineGap * scale) {
            firstLine
            secondLine
        }
        .lineLimit(1)
        .padding(.horizontal, Theme.SessionLine.paddingH * scale)
        .padding(.vertical, Theme.SessionLine.paddingV * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .consoleCard(isPinned || isFollowed ? .followed(providerColor) : .provider(providerColor), scale: scale)
        .waitingPulse(kind.isRequest, scale: scale)
        .arrivalGlow(session, now: now, scale: scale)
        .opacity(kind == .idle ? Theme.Opacity.idleRow : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPinned ? .isSelected : [])
        .accessibilityValue(isFollowed ? Copy.followedRow : "")
        .accessibilityHint(isPinned ? Copy.unpinRowHint : "")
        // Keyed on the state kind, not on `since`: a refresh of the same state does not animate.
        .eventAnimation(value: kind)
    }

    private var firstLine: some View {
        HStack(spacing: gap) {
            StatusDot(color: stateColor, pulses: kind.isRequest || kind == .working, scale: scale)
            title
            Spacer(minLength: 0)
            if isFollowed { FollowedMarker(color: stateColor, scale: scale) }
            time
        }
    }

    private var secondLine: some View {
        HStack(spacing: gap) {
            ProviderTag(provider: session.provider, scale: scale)
            newTag
            StateText(kind: kind, scale: scale)
            action
            tags
        }
    }

    private var title: some View {
        Text(session.title)
            .consoleDisplay(Theme.SessionLine.titleFont, tracking: Theme.SessionLine.titleTracking, scale: scale)
            .foregroundStyle(Theme.Palette.textPrimary)
            .frame(maxWidth: titleMaxWidth, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
    }

    /// The last tool, or nothing: the state text already says what the session does.
    private var action: some View {
        Text(session.lastAction ?? "")
            .consoleMono(Theme.SessionLine.metaFont, tracking: Theme.SessionLine.metaTracking, scale: scale)
            .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var newTag: some View {
        if isUnseen { NewRequestTag(request: RequestKey(session), scale: scale) }
    }

    @ViewBuilder
    private var tags: some View {
        if session.showsBackgroundCommand { OutlinedTag(text: Copy.backgroundCommand, scale: scale) }
        if session.hasEndedProcess { OutlinedTag(text: Copy.processEnded, scale: scale) }
        if session.isStale { OutlinedTag(text: Copy.staleSession, color: Theme.Palette.staleNote, scale: scale) }
    }

    private var time: some View {
        Text(Copy.timeInState(session.timeInState(now: now)))
            .consoleMono(Theme.SessionLine.metaFont, tracking: Theme.SessionLine.metaTracking, scale: scale)
            .monospacedDigit()
            .foregroundStyle(stateColor)
            .fixedSize()
    }
}
