import SwiftUI
import DashboardCore

/// A static SwiftUI layer that moves continuously (ring rotation, waiting pulse, ticker scroll) without SwiftUI
/// ever ticking (Ruling R10): live, `content` is rendered once into a Core Animation layer whose animation the
/// render server replays forever; it is re-rendered only when `key`, the size or the display scale change. Paused
/// (`\.hudMotion`) the layer rests at the resting phase.
///
/// The `--render-preview` snapshots (`\.isSnapshot`) cannot show AppKit layers, so there `content` is drawn by
/// SwiftUI at the resting phase, with the same motion math (`LayerMotion`): reproducible frames.
struct MotionLayer<Key: Hashable, Content: View>: View {
    let motion: LayerMotion
    var sizing = MotionLayerSizing.fill
    /// Room around the frame for content that spills out of it (the glow of a pulse), in points.
    var bleed: CGFloat = 0
    /// Everything `content` depends on: a change re-renders the layer.
    let key: Key
    @ViewBuilder let content: () -> Content

    @Environment(\.hudMotion) private var hudMotion
    @Environment(\.isSnapshot) private var isSnapshot

    var body: some View {
        if isSnapshot {
            still(motion.cycle.value(at: hudMotion.restingPhase))
        } else {
            MotionLayerHost(
                configuration: MotionLayerView.Configuration(
                    motion: motion, sizing: sizing, key: AnyHashable(key), hudMotion: hudMotion,
                    content: AnyView(content().padding(bleed))
                )
            )
            .padding(-bleed)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func still(_ value: Double) -> some View {
        switch motion {
        case .rotation: content().rotationEffect(.degrees(value))
        case .pulse: content().opacity(LayerMotion.opacity(pulse: value))
        case .scroll:
            let copies = Theme.Size.tickerSnapshotCopies
            HStack(spacing: 0) {
                ForEach(0..<copies, id: \.self) { _ in content() }
            }
            .fixedSize()
            .visualEffect { view, proxy in
                view.offset(x: LayerMotion.scroll.layerValue(value, contentWidth: proxy.size.width / CGFloat(copies)))
            }
        }
    }
}

/// Hosts a `MotionLayerView`; every update only hands it the new configuration, which it compares itself.
private struct MotionLayerHost: NSViewRepresentable {
    let configuration: MotionLayerView.Configuration

    func makeNSView(context: Context) -> MotionLayerView { MotionLayerView() }

    func updateNSView(_ view: MotionLayerView, context: Context) {
        view.configuration = configuration
    }
}
