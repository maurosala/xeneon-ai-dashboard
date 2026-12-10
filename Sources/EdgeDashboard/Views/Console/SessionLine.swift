import SwiftUI
import DashboardCore

/// One session on a glass panel: state diamond, title, provider tag, state text, last action, tags and time in state.
/// Requests are amber and pulse (the one pulsing signal), ready answers green and static, errors coral; idle rows are
/// dimmed. `isCompact` puts the provider tag, state, action and tags on a second line (narrow zones). The pinned row is
/// outlined; the row AUTO shows is outlined and marked ◉; an unseen request is tagged NEW. A change of state is
/// animated (0.2 s); a request that just arrived glows once.
struct SessionLine: View {
    let session: SessionSnapshot
    let now: Date
    let isPinned: Bool
    /// The session AUTO shows in the detail.
    var isFollowed = false
    /// A request the user has not seen yet (`ConsoleZones.unseen`).
    var isUnseen = false
    let isCompact: Bool
    /// Longest the title may grow before truncating, so the action keeps room.
    let titleMaxWidth: CGFloat
    let scale: CGFloat

    private var kind: SessionStatusKind { session.state.statusKind }
    private var gap: CGFloat { Theme.SessionLine.itemGap * scale }

    var body: some View {
        content
            .lineLimit(1)
            .padding(.horizontal, Theme.SessionLine.paddingH * scale)
            .padding(.vertical, Theme.SessionLine.paddingV * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(tone, scale: scale)
            .waitingPulse(kind.isRequest, scale: scale)
            .arrivalGlow(session, now: now, scale: scale)
            .opacity(kind == .idle ? Theme.Opacity.idleRow : 1)
            .overlay { if isPinned || isFollowed { SelectionOutline(scale: scale) } }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isPinned ? .isSelected : [])
            .accessibilityValue(isFollowed ? Copy.followedRow : "")
            .accessibilityHint(isPinned ? Copy.unpinRowHint : "")
            // Keyed on the state kind, not on `since`: a refresh of the same state does not animate.
            .eventAnimation(value: kind)
    }

    @ViewBuilder
    private var content: some View {
        if isCompact {
            VStack(alignment: .leading, spacing: Theme.SessionLine.lineGap * scale) {
                HStack(spacing: gap) {
                    diamond
                    title
                    newTag
                    Spacer(minLength: 0)
                    time
                }
                HStack(spacing: gap) {
                    ProviderTag(provider: session.provider, scale: scale)
                    StateText(kind: kind, scale: scale)
                    action
                    tags
                }
            }
        } else {
            HStack(spacing: gap) {
                diamond
                title
                newTag
                ProviderTag(provider: session.provider, scale: scale)
                StateText(kind: kind, scale: scale)
                action
                tags
                time
            }
        }
    }

    /// The state diamond, with ◉ just before it on the row AUTO shows (in the row's leading padding: no shift).
    private var diamond: some View {
        StateDiamond(kind: kind, scale: scale)
            .overlay(alignment: .trailing) {
                if isFollowed {
                    FollowedMarker(scale: scale)
                        .offset(x: -(Theme.Row.diamond + Theme.SessionLine.followedMarkerGap) * scale)
                }
            }
    }

    private var tone: GlassTone {
        switch kind {
        case .awaitingAnswer, .awaitingApproval: .hot
        case .ready: .ready
        case .working, .idle, .failed, .unknown: .cool
        }
    }

    private var title: some View {
        Text(session.title)
            .hudDisplay(Theme.FontSize.project, tracking: Theme.Tracking.project, scale: scale)
            .foregroundStyle(kind.isRequest ? Theme.Palette.hotTitle : Theme.Palette.textPrimary)
            .frame(maxWidth: titleMaxWidth, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
    }

    /// The last tool, or nothing: the state text already says what the session does.
    private var action: some View {
        Text(session.lastAction ?? "")
            .hudMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
            .foregroundStyle(kind.isRequest ? Theme.Palette.hotText : Theme.Palette.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var newTag: some View {
        if isUnseen { NewRequestTag(request: RequestKey(session), scale: scale) }
    }

    @ViewBuilder
    private var tags: some View {
        if session.hasEndedProcess { OutlinedTag(text: Copy.processEnded, scale: scale) }
        if session.isStale { OutlinedTag(text: Copy.staleSession, color: Theme.Palette.staleNote, scale: scale) }
    }

    private var time: some View {
        Text(Copy.timeInState(session.timeInState(now: now)))
            .hudMono(Theme.FontSize.time, tracking: Theme.Tracking.time, scale: scale)
            .monospacedDigit()
            .foregroundStyle(kind.isRequest ? Theme.Palette.waiting : Theme.Palette.textMuted)
            .shadow(color: kind.isRequest ? Theme.Palette.hotGlow : .clear, radius: Theme.Row.timeGlow * scale)
            .fixedSize()
    }
}
