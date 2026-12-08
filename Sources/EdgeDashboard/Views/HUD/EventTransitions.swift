import SwiftUI
import DashboardCore

extension Animation {
    /// The 0.2 s event transition (Global Constraints), or none under "Riduci movimento".
    static func hudEvent(reducesMotion: Bool) -> Animation? {
        reducesMotion ? nil : .easeOut(duration: HUDTiming.eventTransition)
    }
}

extension View {
    /// Animates the changes that come with a change of `value`, and only those: a refresh that leaves `value` alone
    /// (the 5 s tick) is not animated. Nothing animates under "Riduci movimento".
    func eventAnimation<Value: Equatable>(value: Value) -> some View {
        modifier(EventAnimation(value: value))
    }

    /// The one-shot glow of a request row that just arrived (`RequestArrival`).
    func arrivalGlow(_ session: SessionSnapshot, now: Date, scale: CGFloat) -> some View {
        modifier(ArrivalGlow(session: session, now: now, scale: scale))
    }
}

private struct EventAnimation<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.reducesMotion) private var reducesMotion

    func body(content: Content) -> some View {
        content.animation(.hudEvent(reducesMotion: reducesMotion), value: value)
    }
}

/// Flashes the request glow once, up in `HUDTiming.eventTransition` and out by `HUDTiming.arrivalGlowDuration`, when
/// the row appears as a fresh request or becomes one. Between flashes nothing is drawn and nothing ticks. Off under
/// "Riduci movimento" and in the snapshots (`\.isSnapshot`), which must not depend on timing.
private struct ArrivalGlow: ViewModifier {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat

    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.isSnapshot) private var isSnapshot
    @State private var arrivals = 0

    private var kind: SessionStatusKind { session.state.statusKind }

    func body(content: Content) -> some View {
        content
            .background {
                Color.clear.keyframeAnimator(initialValue: 0.0, trigger: arrivals) { view, strength in
                    view.overlay { if strength > 0 { PulseGlow(scale: scale).opacity(strength) } }
                } keyframes: { _ in
                    CubicKeyframe(Theme.Pulse.arrivalPeakOpacity, duration: HUDTiming.eventTransition)
                    CubicKeyframe(0, duration: HUDTiming.arrivalGlowDuration - HUDTiming.eventTransition)
                }
                .allowsHitTesting(false)
            }
            .onAppear { if RequestArrival.isFresh(session, now: now) { flash() } }
            .onChange(of: kind) { old, new in if RequestArrival.didArrive(from: old, to: new) { flash() } }
    }

    private func flash() {
        guard !reducesMotion, !isSnapshot else { return }
        arrivals += 1
    }
}
