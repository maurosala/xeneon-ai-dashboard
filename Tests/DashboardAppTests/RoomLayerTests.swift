import AppKit
import SwiftUI
import Testing
import DashboardCore
@testable import XeneonAIDashboard

@MainActor
struct RoomLayerTests {
    @Test func companionFacesForwardThroughoutStride() throws {
        for step in [-1.0, 0, 1] {
            let sprite = RoomSprite(provider: .claude, dog: true, step: step)
            let renderer = ImageRenderer(content: sprite.frame(width: 160, height: 90))
            renderer.scale = 1
            let pixels = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            // The head is above the body on the forward side of the right-facing pose.
            func opaque(_ x: Int) -> Bool {
                (pixels.colorAt(x: x, y: 54)?.alphaComponent ?? 0) > 0.9
            }
            #expect(opaque(144))
            #expect(!opaque(119))
        }
    }

    @Test func roomBackgroundIndicatorsFollowStreamDuringWork() throws {
        let now = Date.now
        func hasDog(_ provider: Provider, _ state: SessionState, command: Bool) throws -> Bool {
            let session = SessionSnapshot(provider: provider, sessionId: "test", project: "demo",
                                          state: state, lastAction: nil, runsBackgroundCommand: command)
            let renderer = ImageRenderer(content: RoomCharacter(session: session, unit: 1).fixedSize())
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            let pixels = NSBitmapImageRep(cgImage: image)
            // The dog's body is 60 points right of the avatar centre. Ignore text and antialiasing.
            let x = image.width / 2 + 60
            return (0..<image.height).contains { (pixels.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.9 }
        }
        for provider in [Provider.codex, .claude] {
            #expect(try !hasDog(provider, .working(since: now), command: false))
            #expect(try !hasDog(provider, .working(since: now), command: true))
        }
        #expect(try !hasDog(.claude, .ready(since: now), command: false))
        #expect(try hasDog(.claude, .ready(since: now), command: true))
    }

    @Test func changingInactivityFilterRebuildsTheFloorWithoutDoorTraffic() throws {
        let now = Date.now
        let people = (0..<61).map { index in
            SessionSnapshot(provider: .codex, sessionId: String(index), project: "demo",
                            state: .idle(since: now.addingTimeInterval(index < 10 ? -60 : -3600)), lastAction: nil)
        }
        func stage(_ minutes: Int) -> some View {
            RoomStage(sessions: people, filter: nil, now: now, minutes: minutes, visible: [.codex],
                      scale: 1, select: { _ in })
                .environment(\.hudMotion, HUDMotion(isAnimating: true))
                .frame(width: 1884, height: 548)
        }
        func findRoom(_ parent: NSView) -> RoomLayerView? {
            if let room = parent as? RoomLayerView { return room }
            for child in parent.subviews {
                if let room = findRoom(child) { return room }
            }
            return nil
        }
        let host = NSHostingView(rootView: stage(120))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1884, height: 548),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        for minutes in [120, 15, 120] {
            host.rootView = stage(minutes)
            host.layoutSubtreeIfNeeded()
            let room = try #require(findRoom(host))
            let buttons = room.subviews.compactMap { $0 as? NSButton }
            #expect(buttons.count == (minutes == 15 ? 10 : 61))
            #expect(!room.isRunning)
            #expect(Set(buttons.map { $0.frame.width }).count == 1)
            for (index, button) in buttons.enumerated() {
                #expect(!buttons.prefix(index).contains { $0.frame.intersects(button.frame) })
            }
        }
    }

    @Test func largerAvatarIsInFrontForRenderingAndClicksRegardlessOfState() throws {
        let field = RoomField(size: CGSize(width: 350, height: 650), count: 2, scale: 1)
        let view = RoomLayerView(frame: CGRect(origin: .zero, size: field.size))
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        let distant = SessionSnapshot(provider: .codex, sessionId: "distant", project: "distant",
                                    state: .working(since: .now), lastAction: nil)
        for state in [SessionState.waiting(.question, since: .now), .idle(since: .now), .ready(since: .now)] {
            let close = SessionSnapshot(provider: .claude, sessionId: "close", project: "close", state: state, lastAction: nil)
            let roster = RoomRoster()
            roster.movement.sync([distant, close], field: field)
            view.apply(RoomLayerHost(people: [close, distant], field: field, roster: roster,
                                     running: false, select: { _ in }))
            let a = try #require(view.subviews.last as? NSButton)
            let b = try #require(view.subviews.first as? NSButton)
            #expect(a.frame.midY < b.frame.midY)
            let far = try #require(a.layer?.sublayers?.last?.bounds)
            let near = try #require(b.layer?.sublayers?.last?.bounds)
            #expect(abs(far.width / near.width - 0.80) < 0.001)
            #expect(a.frame.width == b.frame.width)
            #expect(a.layer?.zPosition == far.width)
            #expect(b.layer?.zPosition == near.width)
            #expect(near.width > far.width)
            b.setFrameOrigin(CGPoint(x: a.frame.minX, y: a.frame.minY + 25))
            let overlap = view.convert(CGPoint(x: a.frame.midX, y: a.frame.midY), to: view.superview)
            #expect(view.hitTest(overlap) === b)
        }
    }

    @Test func populationResizeAnimatesExistingSpritesAndLabels() throws {
        let size = CGSize(width: 940, height: 440)
        let view = RoomLayerView(frame: CGRect(origin: .zero, size: size))
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        let roster = RoomRoster()
        func show(_ count: Int, animated: Bool = true) {
            let field = RoomField(size: size, count: count, scale: 1)
            let people = (0..<count).map {
                SessionSnapshot(provider: .codex, sessionId: String($0), project: "demo",
                                state: .idle(since: .now), lastAction: nil)
            }
            roster.movement.sync(people, field: field)
            view.apply(RoomLayerHost(people: people, field: field, roster: roster, running: false,
                                     select: { _ in }, animated: animated))
        }
        show(2)
        let button = try #require(view.subviews.first)
        let layer = try #require(button.layer)
        let art = try #require(layer.sublayers?.last)
        let plate = try #require(layer.sublayers?.first)
        #expect(art.animation(forKey: "resize.bounds.size") == nil)
        for count in [3, 2] {
            let width = art.bounds.width
            show(count)
            let animation = try #require(art.animation(forKey: "resize.bounds.size") as? CABasicAnimation)
            let delta = try #require((animation.fromValue as? NSValue)?.sizeValue)
            #expect(abs(art.bounds.width + delta.width - width) < 0.01)
            #expect(count == 3 ? delta.width > 0 : delta.width < 0)
            #expect(animation.duration >= 1 && animation.isAdditive)
            #expect(plate.animation(forKey: "resize.bounds.size")?.duration == animation.duration)
            #expect(layer.animation(forKey: "resize.zPosition")?.duration == animation.duration)
            #expect(!view.isRunning)
        }
        show(3, animated: false)
        #expect(art.animation(forKey: "resize.bounds.size") == nil)
        #expect(plate.animation(forKey: "resize.bounds.size") == nil)
    }

    @Test func stageUsesNativeButtonsAndStopsWhenPaused() throws {
        let field = RoomField(size: CGSize(width: 940, height: 440), count: 1, scale: 1)
        let session = SessionSnapshot(provider: .codex, sessionId: "demo", project: "demo",
                                      state: .working(since: .now), lastAction: nil)
        let roster = RoomRoster()
        roster.movement.sync([session], field: field)
        var selected: String?
        var host = RoomLayerHost(people: [session], field: field,
                                 roster: roster, running: true, select: { selected = $0 })
        let view = RoomLayerView(frame: CGRect(origin: .zero, size: field.size))
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        view.apply(host)
        #expect(view.isRunning)
        let button = try #require(view.subviews.first as? NSButton)
        #expect(button.bounds.width >= 264)
        button.performClick(nil)
        #expect(selected == session.id)
        host = RoomLayerHost(people: [session], field: field,
                             roster: roster, running: false, select: host.select)
        view.apply(host)
        #expect(!view.isRunning)
        #expect(view.subviews.first === button)
        let other = SessionSnapshot(provider: .claude, sessionId: "wait", project: "demo",
                                    state: .waiting(.question, since: .now), lastAction: nil)
        view.apply(RoomLayerHost(people: [other, session], field: field, roster: roster,
                                 running: false, select: { selected = $0 }))
        // At equal Y the last added button is on top.
        let waiting = try #require(view.subviews.first(where: { $0 !== button }) as? NSButton)
        waiting.setFrameOrigin(button.frame.origin)
        let point = view.convert(CGPoint(x: button.frame.midX, y: button.frame.midY), to: view.superview)
        #expect(view.hitTest(point) === waiting)
        view.apply(RoomLayerHost(people: [], field: field, roster: roster, running: false, select: host.select))
        #expect(view.subviews.isEmpty)
    }
}

#if DEBUG
extension RoomLayerTests {
    /// Use .build/measure-crowd for runners that do not forward environment variables.
    nonisolated private static let scenario = ProcessInfo.processInfo.environment["XENEON_ROOM_TIMING"]
        ?? (FileManager.default.fileExists(atPath: ".build/measure-crowd") ? "crowd" : "")
    /// XENEON_ROOM_TIMING=1 for the preview or XENEON_ROOM_TIMING=crowd for 61 synthetic sessions.
    @Test(.enabled(if: ["1", "crowd"].contains(RoomLayerTests.scenario)))
    func roomFrameTiming() async throws {
        let screen = try #require(DisplayLocator.edgeScreen() ?? NSScreen.main)
        let crowd = Self.scenario == "crowd"
        let now = PreviewData.referenceDate
        let people = crowd ? (0..<61).map { index in
            SessionSnapshot(provider: index % 20 == 0 ? .claude : .antigravity,
                            sessionId: String(index), project: "Room demo [\(index)]",
                            state: index < 3 ? .working(since: now) : .ready(since: now), lastAction: nil)
        } : RoomRoster.occupants(PreviewData.sessions, filter: nil, now: now, minutes: 30)
        let size = CGSize(width: min(1884, screen.frame.width), height: min(548, screen.frame.height))
        let field = RoomField(size: size, count: people.count, scale: 1)
        let roster = RoomRoster(movement: RoomMotion(randomSeed: 421))
        roster.movement.sync(people, field: field)
        let host = RoomLayerHost(people: people,
                                 field: field, roster: roster, running: true, select: { _ in })
        let view = RoomLayerView(frame: CGRect(origin: .zero, size: size))
        let rect = CGRect(x: screen.frame.maxX - size.width, y: screen.frame.midY - size.height / 2,
                          width: size.width, height: size.height)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .black
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.contentView = view
        defer { view.stop(); window.orderOut(nil); window.contentView = nil }
        window.orderFrontRegardless()
        view.apply(host)
        try await Task.sleep(for: .seconds(1))
        var stamps: [Double] = []
        view.onFrame = { _ in stamps.append(CACurrentMediaTime()) }
        let start = CACurrentMediaTime()
        let cpuStart = clock()
        try await Task.sleep(for: .seconds(crowd ? 10 : 3))
        let cpuSeconds = Double(clock() - cpuStart) / Double(CLOCKS_PER_SEC)
        print("Room CPU: \(100 * cpuSeconds / (CACurrentMediaTime() - start))% of one core, \(roster.movement.walkers.count) walkers")
        view.onFrame = nil
        let deltas = zip(stamps.dropFirst(), stamps).map { $0 - $1 }.sorted()
        try #require(!deltas.isEmpty)
        let fps = Double(deltas.count) / deltas.reduce(0, +)
        print("Room cadence: \(fps) updates/s, p95 \(deltas[deltas.count * 95 / 100] * 1000) ms, \(people.count) occupants")
        print("Room intervals > 25 ms: \(deltas.filter { $0 > 0.025 }.count) of \(deltas.count)")
        // Check the actual composited position separately from the CPU sample.
        let walker = try #require(roster.movement.walkers.first { id in
            guard let actor = roster.movement.actors[id] else { return false }
            return !actor.resting && actor.remaining > 1.5
        })
        let title = try #require(people.first { $0.id == walker }?.title)
        let button = try #require(view.subviews.first { ($0 as? NSButton)?.toolTip?.contains(title) == true })
        // Measure the composited sprite against a reference integrated on every
        // display callback, even between batched model updates.
        var reference = try #require(roster.movement.actors[walker])
        view.catchUpReference(&reference, field: field)
        var errors: [CGFloat] = []
        var maxDepthError: CGFloat = 0
        var maxSizeError: CGFloat = 0
        var previousFrame: CGRect?
        var expectedMoves = 0, displayedMoves = 0
        view.onFrame = { dt in
            defer { reference.advance(seconds: dt, field: field, bounds: field.bounds) }
            guard let displayed = button.layer?.presentation() else { return }
            let frame = displayed.frame
            if let sprite = displayed.sublayers?.last {
                maxDepthError = max(maxDepthError, abs(displayed.zPosition - sprite.bounds.width))
                let expected = field.spriteBounds(atY: frame.midY).width
                maxSizeError = max(maxSizeError, abs(sprite.bounds.width - expected))
            }
            let point = reference.point
            if let previousFrame, reference.pace > 0.9 {
                expectedMoves += 1
                if frame.origin != previousFrame.origin { displayedMoves += 1 }
            }
            previousFrame = frame
            errors.append(hypot(frame.midX - point.x, frame.midY - point.y))
        }
        try await Task.sleep(for: .seconds(1))
        view.onFrame = nil
        try #require(!errors.isEmpty)
        #expect(maxDepthError < 1)
        #expect(maxSizeError < 1)
        print("Room max sprite width error: \(maxSizeError) pt")
        print("Room max depth error: \(maxDepthError) pt")
        print("Room moving frames: \(displayedMoves) of \(expectedMoves)")
        if expectedMoves > 10 { #expect(displayedMoves * 10 >= expectedMoves * 9) }
        print("Room position error p95: \(errors.sorted()[errors.count * 95 / 100]) pt")
        #expect(errors.sorted()[errors.count * 95 / 100] < 8)
        if let layer = view.layer, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds),
           let context = NSGraphicsContext(bitmapImageRep: bitmap) {
            context.cgContext.translateBy(x: 0, y: view.bounds.height)
            context.cgContext.scaleBy(x: 1, y: -1)
            layer.render(in: context.cgContext)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/room-native.png"))
        }
    }
}
#endif
