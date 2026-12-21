import AppKit
import QuartzCore
import SwiftUI
import DashboardCore

/// Only roster, preference and geometry changes cross the SwiftUI boundary.
struct RoomLayerHost: NSViewRepresentable {
    let people: [SessionSnapshot]
    let field: RoomField
    let roster: RoomRoster
    let running: Bool
    let select: @MainActor (String) -> Void
    var animated = true

    func makeNSView(context: Context) -> RoomLayerView { RoomLayerView(frame: .zero) }
    func updateNSView(_ view: RoomLayerView, context: Context) { view.apply(self) }
    static func dismantleNSView(_ view: RoomLayerView, coordinator: ()) { view.stop() }
}

/// One shared set of poses per outfit. Positions remain continuous at the display
/// cadence; only the small variations in the drawing are quantised.
@MainActor
private final class RoomPoses {
    struct Outfit: Hashable {
        let provider: Provider
        let dog: Bool
    }

    private var images: [Outfit: [Int: CGImage]] = [:]
    private var cycles: [Outfit: [CGImage]] = [:]

    func cycle(_ outfit: Outfit) -> [CGImage]? {
        if let cycle = cycles[outfit] { return cycle }
        let cycle = (-8...8).compactMap { image(outfit, pose: $0) }
        guard cycle.count == 17 else { return nil }
        cycles[outfit] = cycle
        return cycle
    }

    func retain(_ outfits: Set<Outfit>) {
        cycles = cycles.filter { outfits.contains($0.key) }
        images = images.filter { outfits.contains($0.key) }
    }

    func image(_ outfit: Outfit, pose: Int) -> CGImage? {
        if let image = images[outfit]?[pose] { return image }
        let sprite = RoomSprite(provider: outfit.provider, dog: outfit.dog, step: Double(pose) / 8)
        let renderer = ImageRenderer(content: sprite.frame(width: 256, height: 144))
        guard let image = renderer.cgImage else { return nil }
        images[outfit, default: [:]][pose] = image
        return image
    }
}

/// A real button keeps keyboard focus, VoiceOver, hit testing and tooltips in
/// sync with the current position. Only the sprite turns, never its caption.
@MainActor
private final class RoomButton: NSButton {
    private let plate = CALayer()
    private let sprite = CALayer()
    var spriteOffset: CGFloat { sprite.position.y - bounds.midY }
    private var character: RoomCharacter?
    private var density: CGFloat = 0
    private var pose: Int?
    private var left = false
    private(set) var renewAt: CFTimeInterval = 0
    var walking: Bool { renewAt > 0 }
    let outfit: RoomPoses.Outfit
    var choose: (() -> Void)?

    init(outfit: RoomPoses.Outfit) {
        self.outfit = outfit
        super.init(frame: .zero)
        title = ""
        isBordered = false
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.addSublayer(plate)
        layer?.addSublayer(sprite)
        target = self
        action = #selector(pressed)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    @objc private func pressed() { choose?() }

    struct Geometry {
        let center: CGPoint
        let plateSize: CGSize
        let spriteSize: CGSize
        let spriteOffset: CGFloat
    }

    // Sample the presentation before replacing the artwork. A second change
    // mid-transition must start at the visible size, even for stationary actors.
    var displayedGeometry: Geometry {
        let frame = layer?.presentation()?.frame ?? self.frame
        let art = sprite.presentation() ?? sprite
        return Geometry(center: CGPoint(x: frame.midX, y: frame.midY),
                        plateSize: (plate.presentation() ?? plate).bounds.size,
                        spriteSize: art.bounds.size, spriteOffset: art.position.y - frame.height / 2)
    }

    var displayedFrame: CGRect {
        let frame = layer?.presentation()?.frame ?? self.frame
        let size = plate.presentation()?.bounds.size ?? plate.bounds.size
        return CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    func resize(from old: Geometry) {
        guard let layer else { return }
        // Add offsets to the final geometry so walking and perspective can
        // continue independently. No per-frame layout or text rendering.
        func ease(_ target: CALayer, _ key: String, _ from: Any, _ zero: Any) {
            let animation = CABasicAnimation(keyPath: key)
            animation.isAdditive = true
            animation.fromValue = from
            animation.toValue = zero
            animation.duration = 1.6
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            target.add(animation, forKey: "resize." + key)
        }
        let shift = CGPoint(x: old.center.x - frame.midX, y: old.center.y - frame.midY)
        ease(layer, "position", NSValue(point: shift), NSValue(point: .zero))
        ease(sprite, "position.y", old.spriteOffset - spriteOffset, 0)
        for (target, size) in [(plate, old.plateSize), (sprite, old.spriteSize)] {
            let delta = CGSize(width: size.width - target.bounds.width, height: size.height - target.bounds.height)
            ease(target, "bounds.size", NSValue(size: delta), NSValue(size: .zero))
        }
        ease(layer, "zPosition", old.spriteSize.width - sprite.bounds.width, 0)
    }

    func cancelResize() {
        layer?.removeAnimation(forKey: "resize.position")
        layer?.removeAnimation(forKey: "resize.zPosition")
        sprite.removeAnimation(forKey: "resize.position.y")
        sprite.removeAnimation(forKey: "resize.bounds.size")
        plate.removeAnimation(forKey: "resize.bounds.size")
    }

    func configure(_ person: SessionSnapshot, unit: CGFloat, density: CGFloat) {
        let next = RoomCharacter(session: person, unit: unit, showSprite: false)
        guard next != character || density != self.density else { return }
        let renderer = ImageRenderer(content: next.fixedSize())
        renderer.scale = density
        guard let image = renderer.cgImage else { return }
        self.density = density
        character = next
        let label = Copy.providerName(person.provider) + " · " + person.title + " · " + Copy.sessionState(person.state.statusKind)
        toolTip = label
        setAccessibilityLabel(label)
        setAccessibilityHelp("Show session details")
        setFrameSize(CGSize(width: CGFloat(image.width) / density, height: CGFloat(image.height) / density))
        plate.frame = bounds
        plate.contents = image
        sprite.position = CGPoint(x: bounds.midX, y: 82 * unit)
    }

    func place(at point: CGPoint, field: RoomField, step: Double, facingLeft: Bool, poses: RoomPoses) {
        if renewAt > 0 {
            layer?.removeAnimation(forKey: "walk")
            layer?.removeAnimation(forKey: "depth")
            sprite.removeAnimation(forKey: "steps")
            sprite.removeAnimation(forKey: "perspective")
            renewAt = 0
        }
        setFrameOrigin(CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY))
        sprite.bounds = field.spriteBounds(atY: point.y)
        layer?.zPosition = sprite.bounds.width
        let next = Int((step * 8).rounded())
        if pose != next {
            sprite.contents = poses.image(outfit, pose: next)
            pose = next
        }
        if facingLeft != left {
            sprite.transform = CATransform3DMakeScale(facingLeft ? -1 : 1, 1, 1)
            left = facingLeft
        }
    }

    // Mouse tracking uses the view frame. Rebase it to the displayed position
    // on press, even when the compositor is midway through a long segment.
    override func mouseDown(with event: NSEvent) {
        if renewAt > 0, let displayed = layer?.presentation() {
            let current = displayed.frame
            let depth = displayed.zPosition
            let currentBounds = sprite.presentation()?.bounds ?? sprite.bounds
            layer?.removeAnimation(forKey: "walk")
            layer?.removeAnimation(forKey: "depth")
            sprite.removeAnimation(forKey: "steps")
            sprite.removeAnimation(forKey: "perspective")
            renewAt = 0
            // The displayed frame already includes any resize offset. Do not
            // apply it twice or bake a transient scale into the next walk.
            layer?.removeAnimation(forKey: "resize.position")
            setFrameOrigin(current.origin)
            if sprite.animation(forKey: "resize.bounds.size") == nil {
                layer?.zPosition = depth
                sprite.bounds = currentBounds
            }
        }
        super.mouseDown(with: event)
    }

    // Sample the same motion as the live model. Renew before the segment ends
    // so the compositor can interpolate positions even across a late callback.
    func walk(_ actor: RoomMotion.Actor, field: RoomField, now: CFTimeInterval, poses: RoomPoses) {
        guard actor.resting || now >= renewAt else { return }
        place(at: actor.point, field: field, step: actor.step, facingLeft: actor.facingLeft, poses: poses)
        guard !actor.resting, let cycle = poses.cycle(outfit) else { return }
        var preview = actor
        let bounds = field.bounds
        var offsets: [NSValue] = []
        var frames: [CGImage] = []
        // Longer segments amortize AppKit frame changes. Keep the original
        // 60 Hz samples for both the path and the step animation.
        // Spread the first renewal across several frames on a crowded floor.
        let samples = actor.elapsed < 0.1 ? 42 + (actor.seed % 6) * 6 : 84
        offsets.reserveCapacity(samples + 1)
        frames.reserveCapacity(samples + 1)
        for _ in 0...samples {
            if preview.facingLeft != actor.facingLeft || preview.resting { break }
            offsets.append(NSValue(point: CGPoint(x: preview.point.x - actor.point.x, y: preview.point.y - actor.point.y)))
            frames.append(cycle[8 + Int((preview.step * 8).rounded())])
            preview.advance(seconds: 1.0 / 60, field: field, bounds: bounds)
        }
        guard offsets.count >= 5 else { return }
        let duration = Double(offsets.count - 1) / 60
        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = offsets
        path.isAdditive = true
        let gait = CAKeyframeAnimation(keyPath: "contents")
        gait.values = frames
        gait.calculationMode = .discrete
        // Scale the artwork alone. Core Animation interpolates between samples
        // of the same path without resizing the button or rasterizing its text.
        let perspective = CAKeyframeAnimation(keyPath: "bounds.size")
        perspective.isAdditive = true
        let segments = (offsets.count - 1 + 5) / 6
        let sizes = (0...segments).map { index in
            let sample = (index * (offsets.count - 1) + segments / 2) / segments
            let y = actor.point.y + offsets[sample].pointValue.y
            return field.spriteBounds(atY: y)
        }
        // Use the very same samples for scale and stacking, even between turns.
        let base = sprite.bounds
        perspective.values = sizes.map { NSValue(size: CGSize(width: $0.width - base.width, height: $0.height - base.height)) }
        let depth = CAKeyframeAnimation(keyPath: "zPosition")
        depth.isAdditive = true
        depth.values = sizes.map { NSNumber(value: Double($0.width - base.width)) }
        for animation in [path, depth, gait, perspective] {
            animation.beginTime = now
            animation.duration = duration
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        layer?.add(path, forKey: "walk")
        layer?.add(depth, forKey: "depth")
        sprite.add(gait, forKey: "steps")
        sprite.add(perspective, forKey: "perspective")
        // At a turn or stop, finish the segment before switching poses.
        renewAt = now + duration - (offsets.count == samples + 1 ? 0.08 : 0.008)
    }
}

final class RoomLayerView: NSView {
    override var isFlipped: Bool { true }
    private var host: RoomLayerHost?
    private var buttons: [String: RoomButton] = [:]
    private var doorLayers: [String: CALayer] = [:]
    private let poses = RoomPoses()
    private var link: CADisplayLink?
    private var previous: CFTimeInterval?
    private var pendingTime: TimeInterval = 0
    private var pendingSteps = 0
    private var nextUpdate: CFTimeInterval = 0
    #if DEBUG
    var onFrame: ((TimeInterval) -> Void)?
    func catchUpReference(_ actor: inout RoomMotion.Actor, field: RoomField) {
        guard pendingSteps > 0 else { return }
        for _ in 0..<pendingSteps {
            actor.advance(seconds: pendingTime / Double(pendingSteps), field: field, bounds: field.bounds)
        }
    }
    #endif
    var isRunning: Bool { link != nil }

    /// Layer depth changes as actors cross, whereas AppKit normally hit-tests
    /// in subview insertion order. Resolve only on pointer events, not every frame.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point) else { return nil }
        let local = convert(point, from: superview)
        return subviews.reversed().compactMap { $0 as? RoomButton }
            .filter { !$0.isHidden && $0.displayedFrame.contains(local) }
            .max { ($0.layer?.presentation()?.zPosition ?? $0.layer?.zPosition ?? 0) <
                   ($1.layer?.presentation()?.zPosition ?? $1.layer?.zPosition ?? 0) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() }
        else if let host { apply(host) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let host { apply(host) }
    }

    func stop() {
        link?.invalidate()
        link = nil
        previous = nil
        pendingTime = 0
        pendingSteps = 0
        nextUpdate = 0
    }

    func apply(_ config: RoomLayerHost) {
        let keepPaths = config.running && host?.running == true && host?.field == config.field
            && host?.roster.movement === config.roster.movement
        let resize = config.animated && host?.animated == true && host?.field.size == config.field.size
            && host?.field.count != config.field.count && host?.field.unit != config.field.unit
        nextUpdate = 0
        host = config
        wantsLayer = true
        guard let window else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let previousGeometry = resize ? buttons.filter { !$0.value.isHidden }.mapValues(\.displayedGeometry) : [:]
        let ids = Set(config.people.map(\.id))
        for id in buttons.keys where !ids.contains(id) {
            buttons.removeValue(forKey: id)?.removeFromSuperview()
        }
        for person in config.people {
            let id = person.id
            let outfit = outfit(for: person)
            if buttons[id]?.outfit != outfit {
                buttons[id]?.removeFromSuperview()
                let button = RoomButton(outfit: outfit)
                button.choose = { [weak self] in self?.host?.select(id) }
                addSubview(button)
                buttons[id] = button
            }
            if !config.animated { buttons[id]?.cancelResize() }
            buttons[id]?.configure(person, unit: config.field.unit, density: window.backingScaleFactor)
        }
        config.roster.movement.spriteOffsets.merge(buttons.mapValues(\.spriteOffset)) { _, current in current }
        let passages = config.roster.passages
        for id in doorLayers.keys where !passages.contains(where: { $0.id == id }) {
            doorLayers.removeValue(forKey: id)?.removeFromSuperlayer()
        }
        for trip in passages where doorLayers[trip.id] == nil {
            let sprite = CALayer()
            let passage = CALayer()
            passage.masksToBounds = true
            passage.addSublayer(sprite)
            layer?.addSublayer(passage)
            doorLayers[trip.id] = passage
        }
        poses.retain(Set(buttons.values.map(\.outfit) + passages.map { outfit(for: $0.session) }))
        for (index, person) in config.people.enumerated() {
            let actor = config.roster.movement.actors[person.id]
            let entering = config.roster.movement.entering.contains(person.id)
            buttons[person.id]?.isHidden = entering || (config.animated && actor == nil && config.roster.revision > 0)
            if entering { continue }
            if keepPaths, actor?.resting == false, buttons[person.id]?.walking == true,
               RoomMotion.canWalk(person) { continue }
            let point = config.animated ? (actor?.point ?? config.field.spawn(index)) : config.field.spawn(index)
            buttons[person.id]?.place(at: point, field: config.field,
                                      step: config.running && RoomMotion.canWalk(person) ? (actor?.step ?? 0) : 0,
                                      facingLeft: actor?.facingLeft ?? false, poses: poses)
            if let old = previousGeometry[person.id] { buttons[person.id]?.resize(from: old) }
        }
        drawPassages(config, time: ProcessInfo.processInfo.systemUptime)
        if !config.running { stop() }
        else if link == nil {
            let display = displayLink(target: self, selector: #selector(tick(_:)))
            display.add(to: .main, forMode: .common)
            link = display
        }
    }

    private func outfit(for person: SessionSnapshot) -> RoomPoses.Outfit {
        RoomPoses.Outfit(provider: person.provider, dog: person.showsBackgroundCommand)
    }

    @objc private func tick(_ display: CADisplayLink) {
        guard let host else { return }
        let now = display.targetTimestamp
        let dt = now - (previous ?? display.timestamp)
        previous = now
        #if DEBUG
        onFrame?(dt)
        #endif
        let motion = host.roster.movement
        // While the compositor has a valid segment for every walker, combine
        // up to three ticks into one pass through the roster. Keep individual
        // simulation steps and handle door traffic and imminent turns promptly.
        pendingSteps += 1
        pendingTime += min(0.08, dt)
        if motion.walkers.count >= 12, host.roster.passages.isEmpty,
           pendingSteps < 3, now < nextUpdate { return }
        nextUpdate = now + 0.05
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        motion.advance(seconds: pendingTime, steps: pendingSteps) { id, actor in
            guard let button = buttons[id] else { return }
            button.walk(actor, field: host.field, now: now, poses: poses)
            if !actor.resting { nextUpdate = min(nextUpdate, button.renewAt) }
        }
        pendingTime = 0
        pendingSteps = 0
        if !host.roster.passages.isEmpty { drawPassages(host, time: ProcessInfo.processInfo.systemUptime) }
    }

    private func drawPassages(_ host: RoomLayerHost, time: TimeInterval) {
        let opening = host.field.opening
        for trip in host.roster.passages {
            guard let passage = doorLayers[trip.id], let sprite = passage.sublayers?.first else { continue }
            let travelled = trip.travelled(at: time, in: host.field)
            let route = trip.route(in: host.field)
            let along = trip.entering ? route.length - travelled : travelled
            let point = route.point(at: along)
            sprite.transform = trip.entering ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
            let scaledUnit = trip.unit * host.field.perspective(atY: point.y)
            let fit = min(scaledUnit, opening.height / 108)
            let blend = max(0, 1 - max(0, route.approachLength - along) / max(1, min(route.approachLength, 150 * trip.unit)))
            let u = scaledUnit + (fit - scaledUnit) * blend
            passage.frame = CGRect(x: 0, y: 0, width: opening.maxX, height: host.field.size.height)
            sprite.bounds = CGRect(x: 0, y: 0, width: 192 * u, height: 108 * u)
            passage.zPosition = sprite.bounds.width
            sprite.position = point
            let step = sin((trip.distance + travelled / trip.unit) / 10)
            sprite.contents = poses.image(outfit(for: trip.session), pose: Int((step * 8).rounded()))
        }
    }
}
