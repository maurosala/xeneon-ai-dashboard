import SwiftUI
import DashboardCore

/// Session state as a diamond in its colour: filled and glowing while something happens (request, work, ready
/// answer, error), an outline when idle or not updated.
struct StateDiamond: View {
    let kind: SessionStatusKind
    let scale: CGFloat

    var body: some View {
        let color = Theme.Palette.sessionState(kind)
        Group {
            switch kind {
            case .awaitingAnswer, .awaitingApproval:
                Diamond().fill(color).shadow(color: color, radius: Theme.Row.waitingGlow * scale)
            case .working:
                Diamond().fill(color).shadow(color: color, radius: Theme.Row.workingGlow * scale)
            case .ready:
                Diamond().fill(color).shadow(color: color, radius: Theme.SessionLine.readyGlow * scale)
            case .failed:
                Diamond().fill(color).shadow(color: color, radius: Theme.SessionLine.errorGlow * scale)
            case .idle, .unknown:
                Diamond().strokeBorder(color, lineWidth: Theme.Row.idleDiamondBorder * scale)
            }
        }
        .frame(width: Theme.Row.diamond * scale, height: Theme.Row.diamond * scale)
    }
}

/// "WAITING FOR APPROVAL": the state, always written, in its colour; `text` replaces the state's name.
struct StateText: View {
    let kind: SessionStatusKind
    var text: String?
    var size = Theme.SessionLine.stateFont
    var tracking = Theme.SessionLine.stateTracking
    let scale: CGFloat

    var body: some View {
        Text(text ?? Copy.sessionState(kind))
            .hudMono(size, tracking: tracking, scale: scale, weight: .semibold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.sessionState(kind))
            .fixedSize()
    }
}

/// Provider name as an outlined mono tag in the provider colour; `text` replaces the name ("ONLY CLAUDE").
struct ProviderTag: View {
    let provider: Provider
    var text: String?
    let scale: CGFloat

    var body: some View {
        OutlinedTag(text: text ?? Copy.providerName(provider), color: Theme.Palette.provider(provider), scale: scale)
            .opacity(Theme.Opacity.tag)
    }
}

/// "PROCESS ENDED", "STALE DATA": small muted outlined tags after the action.
struct OutlinedTag: View {
    let text: String
    var color = Theme.Palette.textMuted
    let scale: CGFloat

    var body: some View {
        Text(text)
            .hudMono(Theme.SessionLine.tagFont, tracking: Theme.SessionLine.tagTracking, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.SessionLine.tagPaddingH * scale)
            .padding(.vertical, Theme.SessionLine.tagPaddingV * scale)
            .overlay { Rectangle().strokeBorder(color, lineWidth: Theme.SessionLine.tagBorder * scale) }
            .fixedSize()
    }
}

/// The outline around the pinned row, just outside its panel: white and glowing, whatever the row's tone.
struct SelectionOutline: View {
    let scale: CGFloat

    var body: some View {
        Rectangle()
            .strokeBorder(
                Theme.Palette.selection.opacity(Theme.SessionLine.selectionOpacity),
                lineWidth: Theme.SessionLine.selectionWidth * scale
            )
            .shadow(color: Theme.Palette.selection, radius: Theme.SessionLine.selectionGlow * scale)
            .padding(-Theme.SessionLine.selectionInset * scale)
            .allowsHitTesting(false)
    }
}

/// "NEW" on a request the user has not seen: an amber outlined tag, like the provider tag. It glows once per request
/// (`HUDTiming.arrivalGlowDuration`), the first time the tag shows it: a row rebuilt by a layout change or a reopened
/// detail does not glow again (`\.requestHighlights`). Only where event transitions run: with Still, Reduce Motion and
/// in the snapshots it is the tag alone.
struct NewRequestTag: View {
    /// The request tagged: its session and the start of its wait.
    let request: RequestKey
    let scale: CGFloat

    @Environment(\.stopsMotion) private var stopsMotion
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.requestHighlights) private var requestHighlights
    @State private var highlights = 0

    var body: some View {
        OutlinedTag(text: Copy.newRequestTag, color: Theme.Palette.waiting, scale: scale)
            .opacity(Theme.Opacity.tag)
            .keyframeAnimator(initialValue: 0.0, trigger: highlights) { tag, strength in
                tag.shadow(color: Theme.Palette.hotPulse.opacity(strength), radius: Theme.SessionLine.newTagGlow * scale)
            } keyframes: { _ in
                CubicKeyframe(Theme.Pulse.arrivalPeakOpacity, duration: HUDTiming.eventTransition)
                CubicKeyframe(0, duration: HUDTiming.arrivalGlowDuration - HUDTiming.eventTransition)
            }
            .onAppear(perform: glowIfNew)
            .onChange(of: request) { glowIfNew() }
    }

    /// Claims the request even when motion is stopped, so turning Live on later does not glow an old request.
    private func glowIfNew() {
        guard !isSnapshot, let requestHighlights, requestHighlights.claim(request), !stopsMotion else { return }
        highlights += 1
    }
}

/// "◉" of the row AUTO shows, placed left of the state diamond in the row's leading padding: white like the outline,
/// not read aloud (the row says "Shown by supervision").
struct FollowedMarker: View {
    let scale: CGFloat

    var body: some View {
        Image(systemName: Theme.Symbol.followed)
            .font(.hudMono(size: Theme.SessionLine.followedMarkerFont, scale: scale))
            .foregroundStyle(Theme.Palette.selection)
            .fixedSize()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
