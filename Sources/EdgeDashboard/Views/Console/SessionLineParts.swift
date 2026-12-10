import SwiftUI
import DashboardCore

/// "WAITING FOR APPROVAL": the state, always written, in its colour; `text` replaces the state's name.
struct StateText: View {
    let kind: SessionStatusKind
    var text: String?
    var size = Theme.SessionLine.metaFont
    var tracking = Theme.SessionLine.metaTracking
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Text(text ?? Copy.sessionState(kind))
            .consoleMono(size, tracking: tracking, scale: scale, weight: .semibold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.sessionState(kind, highContrast: increaseContrast))
            .fixedSize()
    }
}

/// "PROCESS ENDED", "STALE DATA": small muted outlined tags after the action.
struct OutlinedTag: View {
    let text: String
    /// Secondary text unless a tone is given.
    var color: Color?
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let color = color ?? Theme.Palette.secondaryText(highContrast: increaseContrast)
        return Text(text)
            .consoleMono(Theme.SessionLine.tagFont, tracking: Theme.SessionLine.tagTracking, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.SessionLine.tagPaddingH * scale)
            .padding(.vertical, Theme.SessionLine.tagPaddingV * scale)
            .overlay { Rectangle().strokeBorder(color, lineWidth: Theme.SessionLine.tagBorder * scale) }
            .fixedSize()
    }
}

/// "NEW" on a request the user has not seen: an amber tag with dark text, shaped like the provider tag. It glows once
/// per request (`HUDTiming.arrivalGlowDuration`), the first time the tag shows it: a row rebuilt by a layout change or
/// a reopened detail does not glow again (`\.requestHighlights`). Only where event transitions run: with Still, Reduce
/// Motion and in the snapshots it is the tag alone.
struct NewRequestTag: View {
    /// The request tagged: its session and the start of its wait.
    let request: RequestKey
    let scale: CGFloat

    @Environment(\.stopsMotion) private var stopsMotion
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.requestHighlights) private var requestHighlights
    @State private var highlights = 0

    var body: some View {
        Text(Copy.newRequestTag)
            .consoleMono(Theme.SessionLine.metaFont, tracking: Theme.Component.tagTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.background)
            .fixedSize()
            .padding(.horizontal, Theme.SessionLine.newTagPaddingH * scale)
            .padding(.vertical, Theme.SessionLine.newTagPaddingV * scale)
            .background {
                RoundedRectangle(cornerRadius: Theme.SessionLine.newTagRadius * scale, style: .continuous)
                    .fill(Theme.Palette.waiting)
            }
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

/// "◉" of the row AUTO shows, left of the age: not read aloud (the row says "Shown by supervision").
struct FollowedMarker: View {
    let color: Color
    let scale: CGFloat

    var body: some View {
        Image(systemName: Theme.Symbol.followed)
            .font(.consoleMono(size: Theme.SessionLine.followedMarkerFont, scale: scale))
            .foregroundStyle(color)
            .fixedSize()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
