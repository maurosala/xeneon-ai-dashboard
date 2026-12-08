import AppKit
import QuartzCore
import SwiftUI
import DashboardCore

/// One Core Animation layer holding a rendered SwiftUI view, animated by a `LayerMotion` in the render server
/// (Ruling R10), so the app spends no CPU per frame. The animation starts `HUDMotion.elapsed` into its cycle, so
/// every layer stays in step whenever it was added; paused, it is removed and the layer rests at the resting phase.
final class MotionLayerView: NSView {
    struct Configuration {
        let motion: LayerMotion
        let sizing: MotionLayerSizing
        let key: AnyHashable
        let hudMotion: HUDMotion
        /// Rendered into the layer only when the key, the size or the scale change.
        let content: AnyView
    }

    /// What the current snapshot was rendered for.
    private struct Snapshot: Equatable {
        let key: AnyHashable
        let size: CGSize
        let scale: CGFloat
    }

    /// What the current animation was built for.
    private struct Animation: Equatable {
        let motion: LayerMotion
        let hudMotion: HUDMotion
        let contentWidth: CGFloat
    }

    private static let animationKey = "motion"

    var configuration: Configuration? {
        didSet { refresh() }
    }

    private let contentLayer = CALayer()
    private var snapshot: Snapshot?
    private var animation: Animation?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(contentLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Same coordinates as SwiftUI: y grows downwards.
    override var isFlipped: Bool { true }

    /// Decoration only: clicks go to the SwiftUI views around it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        refresh()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refresh()
    }

    private func refresh() {
        guard let configuration, let scale = window?.backingScaleFactor,
              bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        render(configuration, scale: scale)
        animate(configuration)
        CATransaction.commit()
    }

    private func render(_ configuration: Configuration, scale: CGFloat) {
        let target = Snapshot(key: configuration.key, size: bounds.size, scale: scale)
        guard target != snapshot else { return }
        snapshot = target
        let content = configuration.content
        let sized = switch configuration.sizing {
        case .fill: AnyView(content.frame(width: bounds.width, height: bounds.height))
        case .natural: AnyView(content.fixedSize())
        }
        let renderer = ImageRenderer(content: sized)
        renderer.scale = scale
        let image = renderer.cgImage
        contentLayer.contents = image
        contentLayer.contentsScale = scale
        let size = image.map { CGSize(width: CGFloat($0.width) / scale, height: CGFloat($0.height) / scale) } ?? .zero
        contentLayer.bounds = CGRect(origin: .zero, size: size)
        contentLayer.position = switch configuration.sizing {
        case .fill: CGPoint(x: bounds.midX, y: bounds.midY)
        case .natural: CGPoint(x: size.width / 2, y: bounds.midY)
        }
    }

    private func animate(_ configuration: Configuration) {
        let motion = configuration.motion, hudMotion = configuration.hudMotion
        let target = Animation(motion: motion, hudMotion: hudMotion, contentWidth: contentLayer.bounds.width)
        guard target != animation else { return }
        animation = target
        contentLayer.removeAnimation(forKey: Self.animationKey)
        let rest = motion.layerValue(motion.cycle.value(at: hudMotion.restingPhase), contentWidth: target.contentWidth)
        contentLayer.setValue(rest, forKeyPath: motion.keyPath)
        guard hudMotion.isAnimating else { return }
        contentLayer.add(cycleAnimation(target), forKey: Self.animationKey)
    }

    /// One period of the cycle, replayed forever by the render server, begun as far back as the animations run.
    private func cycleAnimation(_ target: Animation) -> CAKeyframeAnimation {
        let cycle = target.motion.cycle
        let frames = cycle.keyframes
        let animation = CAKeyframeAnimation(keyPath: target.motion.keyPath)
        animation.values = frames.map { target.motion.layerValue($0, contentWidth: target.contentWidth) }
        animation.keyTimes = frames.indices.map { NSNumber(value: Double($0) / Double(frames.count - 1)) }
        animation.calculationMode = .linear
        animation.duration = cycle.period
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        let rate = HUDTiming.framesPerSecond
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        let now = contentLayer.convertTime(CACurrentMediaTime(), from: nil)
        animation.beginTime = now - target.hudMotion.elapsed(at: Date())
        return animation
    }
}
