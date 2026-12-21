import Foundation
import DashboardCore

/// The grid spaces out arrivals. Walkers share the entire floor.
struct RoomField: Equatable {
    let size: CGSize
    let scale: CGFloat
    let count: Int
    let wall: CGFloat
    let side: CGFloat
    let unit: CGFloat
    let columns: Int
    let rows: Int

    init(size: CGSize, count: Int, scale: CGFloat) {
        self.size = size
        self.scale = scale
        self.count = count
        side = min(110 * scale, size.width * 0.145, size.height * 0.31)
        let floorWidth = max(0, size.width - side)
        wall = min(size.height * 0.21, 112 * scale)
        let height = max(1, size.height - wall)
        let n = max(1, count)
        func capacity(_ cols: Int) -> CGFloat {
            let lines = (n + cols - 1) / cols
            return min(floorWidth / CGFloat(cols) / 272, height / CGFloat(lines) / 224)
        }
        columns = (1...n).max { capacity($0) < capacity($1) } ?? 1
        rows = (n + columns - 1) / columns
        // Preserve legibility in a crowded room, but keep the entire nameplate on screen.
        let preferred = min(scale * 1.32, capacity(columns))
        unit = max(0.01, min(preferred, floorWidth / 280, height / 244))
    }

    var door: CGPoint { CGPoint(x: size.width - side / 2, y: (size.height + wall) / 2) }
    var doorway: CGRect {
        let halfHeight = min(side * 0.8, (size.height - wall) * 0.32)
        return CGRect(x: door.x - side * 0.44, y: door.y - halfHeight, width: side * 0.88, height: 2 * halfHeight)
    }
    var opening: CGRect {
        let d = doorway
        return CGRect(x: d.minX + side * 0.055, y: d.minY + side * 0.28,
                      width: d.width - side * 0.11, height: d.height - side * 0.34)
    }
    var bounds: CGRect {
        CGRect(x: 136 * unit, y: wall + 112 * unit,
               width: max(0, size.width - side - 272 * unit), height: max(0, size.height - wall - 224 * unit))
    }

    // Screen Y increases from the back wall toward the viewer.
    func perspective(atY y: CGFloat) -> CGFloat {
        let floor = bounds
        guard floor.height > 0 else { return 1 }
        let near = min(1, max(0, (y - floor.minY) / floor.height))
        return 0.80 + 0.20 * near
    }

    func spriteBounds(atY y: CGFloat) -> CGRect {
        let u = unit * perspective(atY: y)
        return CGRect(x: 0, y: 0, width: 192 * u, height: 108 * u)
    }

    func spawn(_ index: Int) -> CGPoint {
        let row = index / columns
        let occupants = min(columns, count - row * columns)
        let fx = (CGFloat(index % columns) + 0.5) / CGFloat(max(1, occupants))
        let fy = rows == 1 ? 0.5 : CGFloat(row) / CGFloat(rows - 1)
        return CGPoint(x: min(bounds.maxX, max(bounds.minX, fx * (size.width - side))), y: bounds.minY + fy * bounds.height)
    }

}

/// Shared between the SwiftUI lifecycle (roster changes) and the AppKit display
/// link. A step never publishes a SwiftUI state change.
final class RoomMotion {
    static func canWalk(_ session: SessionSnapshot) -> Bool {
        switch session.state {
        case .idle, .failed, .waiting: false
        case .working, .ready, .unknown: !session.hasEndedProcess
        }
    }

    // A copy of the actor used for Core Animation must make exactly the same
    // choices as the live actor. Each has its own value-type random stream.
    struct MotionRandom: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
            value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
            return value ^ (value >> 31)
        }
    }

    private var random: MotionRandom

    init(randomSeed: UInt64 = .random(in: .min ... .max)) {
        random = MotionRandom(state: randomSeed)
    }

    struct Actor {
        static func speed(seed: Int, field: RoomField) -> Double {
            (92 + Double(seed % 4) * 9) * field.unit
        }

        var point: CGPoint
        let seed: Int
        var distance: Double = 0
        var random: MotionRandom
        var facingLeft = false
        var canWalk: Bool
        var pauseFactor: Double
        var resting = false
        var remaining: TimeInterval = 0
        var elapsed: TimeInterval = 0
        var bearing = 0.0
        var turnIn = 0.0
        var turnRemaining = 0.0
        var turnRate = 0.0

        mutating func chooseHeading(in bounds: CGRect, fromDoor: Bool = false) {
            bearing = fromDoor ? .pi + Double.random(in: -1...1, using: &random)
                               : Double.random(in: -.pi ... .pi, using: &random)
            if (point.x <= bounds.minX + 1 && cos(bearing) < 0) ||
               (point.x >= bounds.maxX - 1 && cos(bearing) > 0) { bearing = .pi - bearing }
            if (point.y <= bounds.minY + 1 && sin(bearing) < 0) ||
               (point.y >= bounds.maxY - 1 && sin(bearing) > 0) { bearing = -bearing }
            facingLeft = cos(bearing) < 0
            turnIn = Double.random(in: 0.8...3.4, using: &random)
            turnRemaining = 0
        }

        mutating func steer(_ dt: Double) {
            turnIn -= dt
            if turnIn <= 0 {
                let arc = Double.random(in: 0.4...2.1, using: &random)
                turnRemaining = Double.random(in: 0.65...1.5, using: &random)
                turnRate = (Bool.random(using: &random) ? arc : -arc) / turnRemaining
                turnIn = turnRemaining + Double.random(in: 0.55...3.5, using: &random)
            }
            if turnRemaining > 0 {
                let step = min(dt, turnRemaining)
                bearing += step * turnRate
                turnRemaining -= step
            }
        }

        mutating func startPhase(rest: Bool) {
            resting = rest
            elapsed = 0
            remaining = rest ? Double.random(in: 2...5, using: &random) * pauseFactor
                             : Double.random(in: 7...14, using: &random)
        }

        var pace: Double {
            resting ? 0 : min(1, min(elapsed, remaining) / 0.32)
        }

        mutating func advance(seconds: Double, field: RoomField, bounds: CGRect) {
            let dt = min(seconds, 0.08)
            elapsed += dt
            remaining -= dt
            if remaining <= 0 {
                startPhase(rest: !resting)
                if !resting { chooseHeading(in: bounds) }
            }
            guard !resting else { return }
            let stride = dt * pace * Self.speed(seed: seed, field: field)
            steer(dt)
            let dx = cos(bearing)
            let dy = sin(bearing)
            let x = point.x + stride * dx
            let y = point.y + stride * dy
            if abs(dx) > 0.05 { facingLeft = dx < 0 }
            if x < bounds.minX || x > bounds.maxX {
                bearing = .pi - bearing
                turnRate = -turnRate
                facingLeft = x > bounds.maxX
            }
            if y < bounds.minY || y > bounds.maxY {
                bearing = -bearing
                turnRate = -turnRate
            }
            point = CGPoint(x: min(bounds.maxX, max(bounds.minX, x)),
                                  y: min(bounds.maxY, max(bounds.minY, y)))
            distance += stride / field.unit
        }

        var step: Double { sin(distance / 10) * pace }
    }

    var spriteOffsets: [String: CGFloat] = [:]
    private(set) var actors: [String: Actor] = [:]
    private var field: RoomField?
    private(set) var walkers: [String] = []
    private var nextSeed = 0

    func sync(_ people: [SessionSnapshot], field next: RoomField) {
        let ids = Set(people.map(\.id))
        spriteOffsets = spriteOffsets.filter { ids.contains($0.key) }
        actors = actors.filter { ids.contains($0.key) }
        walkers = people.filter(Self.canWalk).map(\.id)
        let bounds = next.bounds
        for (index, person) in people.enumerated() {
            let enabled = Self.canWalk(person)
            let factor = person.state.isWorking && !person.isStale ? 1.0 : 2.0
            var actor: Actor
            if let current = actors[person.id] {
                actor = current
                actor.pauseFactor = factor
                if current.canWalk != enabled {
                    actor.canWalk = enabled
                    actor.startPhase(rest: !enabled)
                    if enabled { actor.chooseHeading(in: bounds) }
                } else if enabled && actor.resting && current.pauseFactor != factor {
                    // Preserve elapsed time when the state changes during a break.
                    let duration = (actor.elapsed + actor.remaining) * factor / current.pauseFactor
                    actor.remaining = max(0, duration - actor.elapsed)
                }
                actor.point.x = min(bounds.maxX, max(bounds.minX, actor.point.x))
                actor.point.y = min(bounds.maxY, max(bounds.minY, actor.point.y))
            } else {
                let point = next.spawn(index)
                actor = Actor(point: point, seed: nextSeed, random: MotionRandom(state: random.next()),
                              canWalk: enabled, pauseFactor: factor)
                nextSeed += 1
                actor.startPhase(rest: !enabled)
                actor.chooseHeading(in: bounds)
            }
            if field?.size != next.size { actor.point = next.spawn(index) }
            actors[person.id] = actor
        }
        field = next
    }

    var entering: Set<String> = []

    func finishEntry(id: String, at point: CGPoint, distance: Double, field: RoomField) {
        entering.remove(id)
        guard var actor = actors[id] else { return }
        let bounds = field.bounds
        actor.point = CGPoint(x: min(bounds.maxX, max(bounds.minX, point.x)),
                              y: min(bounds.maxY, max(bounds.minY, point.y - (spriteOffsets[id] ?? 0))))
        actor.distance = distance
        actor.chooseHeading(in: bounds, fromDoor: true)
        if actor.canWalk { actor.elapsed = 0.32 }
        actors[id] = actor
    }

    func advance(seconds: Double, steps: Int = 1, render: (String, Actor) -> Void = { _, _ in }) {
        guard let field, seconds > 0 else { return }
        let bounds = field.bounds
        for id in walkers where !entering.contains(id) {
            guard var actor = actors[id] else { continue }
            let wasResting = actor.resting
            let dt = seconds / Double(steps)
            for _ in 0..<steps {
                actor.advance(seconds: dt, field: field, bounds: bounds)
            }
            actors[id] = actor
            if !actor.resting || !wasResting { render(id, actor) }
        }
    }
}
