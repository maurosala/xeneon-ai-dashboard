import SwiftUI
import DashboardCore

struct RoomRoster {
    struct Passage: Identifiable {
        var entering = false
        var session: SessionSnapshot
        let initialField: RoomField
        let origin: CGPoint
        let start: TimeInterval
        var id: String { session.id }
        let speed: Double
        let unit: CGFloat
        let distance: Double

        // Align with the opening before crossing it. Continue until the entire
        // sprite (including the dog) has passed behind the far jamb.
        func route(in field: RoomField) -> Route {
            // Project the starting point onto the resized floor, keeping the door on its right.
            var origin = self.origin
            if field.size != initialField.size || field.scale != initialField.scale {
                origin.x *= (field.size.width - field.side) / max(1, initialField.size.width - initialField.side)
                origin.y = field.wall + (origin.y - initialField.wall) * (field.size.height - field.wall)
                    / max(1, initialField.size.height - initialField.wall)
            }
            let opening = field.opening
            origin.x = min(origin.x, opening.minX)
            let approach = CGPoint(x: max(origin.x, opening.minX - 96 * unit), y: opening.midY)
            return Route(origin: origin, approach: approach, endX: opening.maxX + 96 * unit)
        }

        struct Route {
            let origin: CGPoint
            let approach: CGPoint
            let endX: CGFloat
            var approachLength: Double { hypot(approach.x - origin.x, approach.y - origin.y) }
            var length: Double { approachLength + endX - approach.x }

            func point(at distance: Double) -> CGPoint {
                let first = approachLength
                if distance < first {
                    let t = distance / first
                    return CGPoint(x: origin.x + (approach.x - origin.x) * t,
                                   y: origin.y + (approach.y - origin.y) * t)
                }
                return CGPoint(x: min(endX, approach.x + distance - first), y: approach.y)
            }
        }

        func travelled(at time: TimeInterval, in field: RoomField) -> Double {
            let distance = max(0, time - start) * speed
            let length = route(in: field).length
            if field.size == initialField.size && field.scale == initialField.scale { return min(length, distance) }
            return length * min(1, distance / max(0.001, route(in: initialField).length))
        }

        func opensAt(in field: RoomField) -> TimeInterval {
            guard !entering else { return start }
            // Resizing changes the path length but preserves the fraction travelled.
            let path = route(in: field)
            let approachTime = (finish(in: field) - start) * path.approachLength / path.length
            return start + max(0, approachTime - 0.25)
        }

        func finish(in field: RoomField) -> TimeInterval { start + route(in: initialField).length / speed }
    }

    var passages: [Passage] = []
    // Advance only at roster changes and passage deadlines, never on a display tick.
    private var passageTime: TimeInterval = 0

    func doorSchedule(in field: RoomField) -> (open: Bool, next: TimeInterval?) {
        let finish = passages.map { $0.finish(in: field) }.min()
        guard let opening = passages.map({ $0.opensAt(in: field) }).min() else { return (false, nil) }
        return opening <= passageTime ? (true, finish) : (false, opening)
    }

    private(set) var revision = 0
    let movement: RoomMotion

    init(movement: RoomMotion = RoomMotion()) { self.movement = movement }

    // Providers can publish their existing sessions after the stage first appears.
    // These belong on the floor, just like sessions revealed by a filter change.
    static func arrivals(_ people: [SessionSnapshot], knownIDs: Set<String>, openedAt: Date) -> Set<String> {
        Set(people.lazy.filter { !knownIDs.contains($0.id) && $0.state.since >= openedAt }.map(\.id))
    }

    static func occupants(_ sessions: [SessionSnapshot], filter: Provider?, now: Date, minutes: Int) -> [SessionSnapshot] {
        sessions.filter { session in
            guard !session.hasEndedProcess, filter == nil || session.provider == filter else { return false }
            if case .failed = session.state {
                return SessionGroups.showsError(session, now: now, window: TimeInterval(minutes) * 60)
            }
            if session.state.isWorking || session.state.isWaiting || session.runsBackgroundCommand == true {
                return true
            }
            let since = session.expiredResultSince ?? session.state.since
            return now.timeIntervalSince(since) < TimeInterval(minutes) * 60
        }.sorted { $0.id < $1.id }
    }

    mutating func update(from old: [SessionSnapshot], to new: [SessionSnapshot], visible: Set<Provider>,
                         field: RoomField, time: TimeInterval, animated: Bool, arrivals: Set<String> = []) {
        passageTime = time
        let current = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let ids = current.keys
        let interrupted = passages.filter { $0.entering && !ids.contains($0.id) }
        passages.removeAll { !animated || ids.contains($0.id) != $0.entering || !visible.contains($0.session.provider) }
        for index in passages.indices where passages[index].entering {
            if let snapshot = current[passages[index].id] { passages[index].session = snapshot }
        }
        for (index, session) in old.enumerated() where !ids.contains(session.id)
            && visible.contains(session.provider) && animated {
            if let entry = interrupted.first(where: { $0.id == session.id }) {
                let travelled = entry.travelled(at: time, in: entry.initialField)
                let offset = entry.route(in: entry.initialField).length - travelled
                passages.append(Passage(session: session, initialField: entry.initialField, origin: entry.origin, start: time - offset / entry.speed,
                                        speed: entry.speed, unit: entry.unit, distance: (travelled - offset) / entry.unit))
                continue
            }
            let actor = movement.actors[session.id]
            var origin = actor?.point ?? field.spawn(index)
            origin.y += movement.spriteOffsets[session.id] ?? 0
            let speed = RoomMotion.Actor.speed(seed: actor?.seed ?? index, field: field)
            passages.append(Passage(session: session, initialField: field, origin: origin, start: time, speed: speed, unit: field.unit,
                              distance: actor?.distance ?? 0))
        }
        revision &+= 1
        let next = RoomField(size: field.size, count: new.count, scale: field.scale)
        movement.sync(new, field: next)
        if animated && !arrivals.isEmpty {
            let landing = CGPoint(x: max(next.bounds.minX, next.bounds.maxX - 48 * next.unit), y: next.opening.midY)
            for person in new where arrivals.contains(person.id) {
                guard let actor = movement.actors[person.id] else { continue }
                passages.append(Passage(entering: true, session: person, initialField: next, origin: landing, start: time,
                                        speed: RoomMotion.Actor.speed(seed: actor.seed, field: next),
                                        unit: next.unit, distance: 0))
            }
        }
        movement.entering = Set(passages.filter(\.entering).map(\.id))
    }

    mutating func finishPassages(through time: TimeInterval, field: RoomField) {
        passageTime = time
        for entry in passages where entry.entering && entry.finish(in: field) <= time {
            movement.finishEntry(id: entry.id, at: entry.route(in: field).origin, distance: entry.route(in: field).length / entry.unit, field: field)
        }
        passages.removeAll { $0.finish(in: field) <= time }
    }
}

struct RoomStage: View {
    let sessions: [SessionSnapshot]
    let filter: Provider?
    let now: Date
    let minutes: Int
    let visible: Set<Provider>
    let scale: CGFloat
    let select: @MainActor (String) -> Void

    var body: some View {
        let people = RoomRoster.occupants(sessions, filter: filter, now: now, minutes: minutes)
        // A manual filter change starts a fresh layout. Only changes within the
        // same filter should animate sessions passing through the door.
        RoomScene(people: people, knownIDs: Set(sessions.map(\.id)), visible: visible,
                  scale: scale, select: select)
            .id(filter)
            .id(minutes)
    }
}

private struct RoomScene: View {
    private struct Population: Equatable {
        let people: [SessionSnapshot]
        let knownIDs: Set<String>
    }
    let people: [SessionSnapshot]
    let knownIDs: Set<String>
    let visible: Set<Provider>
    let scale: CGFloat
    let select: @MainActor (String) -> Void
    @Environment(\.hudMotion) private var motion
    @State private var roster = RoomRoster()
    @State private var openedAt = Date()
    @Environment(\.isSnapshot) private var isSnapshot

    var body: some View {
        GeometryReader { proxy in
            let field = RoomField(size: proxy.size, count: people.count, scale: scale)
            let door = roster.doorSchedule(in: field)
            let running = motion.isAnimating && (!roster.passages.isEmpty || people.contains(where: RoomMotion.canWalk))
            ZStack {
                RoomBackdrop(field: field, open: door.open).equatable()
                if isSnapshot {
                    ForEach(Array(people.enumerated()), id: \.element.id) { index, session in
                        let point = field.spawn(index)
                        RoomCharacter(session: session, unit: field.unit,
                                      spriteScale: field.perspective(atY: point.y))
                            .position(point)
                            .zIndex(Double(field.spriteBounds(atY: point.y).width))
                    }
                } else {
                    RoomLayerHost(people: people, field: field, roster: roster, running: running, select: select, animated: motion.isAnimating)
                        .frame(width: field.size.width, height: field.size.height)
                }
                if people.isEmpty && roster.passages.isEmpty {
                    Text("No recent sessions").foregroundStyle(Theme.Palette.textMuted)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12 * scale))
            .overlay { RoundedRectangle(cornerRadius: 12 * scale).strokeBorder(Theme.Palette.border) }
            .onChange(of: field, initial: true) { previous, next in
                if previous.size != next.size || previous.scale != next.scale || roster.movement.actors.isEmpty {
                    roster.movement.sync(people, field: next)
                }
            }
            .onChange(of: Population(people: people, knownIDs: knownIDs)) { old, new in
                roster.update(from: old.people, to: new.people, visible: visible,
                              field: RoomField(size: proxy.size, count: old.people.count, scale: scale),
                              time: ProcessInfo.processInfo.systemUptime, animated: motion.isAnimating,
                              arrivals: RoomRoster.arrivals(new.people, knownIDs: old.knownIDs, openedAt: openedAt))
            }
            .onChange(of: motion.isAnimating) { if !motion.isAnimating { roster.finishPassages(through: .infinity, field: field) } }
            .task(id: door.next) {
                guard let deadline = door.next else { return }
                let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime)
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                roster.finishPassages(through: max(deadline, ProcessInfo.processInfo.systemUptime), field: field)
            }
        }
    }
}

struct RoomCharacter: View, Equatable {
    let session: SessionSnapshot
    let unit: CGFloat
    var showSprite = true
    var spriteScale: CGFloat = 1

    private func caption(_ session: SessionSnapshot) -> String {
        if session.isStale { return "STALE" }
        let label = session.state.isWaiting ? Copy.providerName(session.provider) : Copy.sessionState(session.state.statusKind)
        return session.runsBackgroundCommand == true ? "BG · " + label : label
    }

    var body: some View {
        let u = unit
        let status = session.state.statusKind
        let dog = session.runsBackgroundCommand == true
        return VStack(spacing: 0) {
            Group {
                if session.state.isWaiting {
                    Text(Copy.sessionState(status))
                        .font(.system(size: 13 * u, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8 * u).padding(.vertical, 4 * u)
                        .foregroundStyle(Theme.Palette.bar)
                        .background(Theme.Palette.hot, in: RoundedRectangle(cornerRadius: 5 * u))
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.Palette.hot).frame(width: 7 * u, height: 7 * u)
                                .rotationEffect(.degrees(45)).offset(y: 3 * u)
                        }
                } else if status == .failed {
                    Text("💀")
                        .font(.system(size: 24 * u))
                        .offset(x: 44 * u)
                } else if session.state.isIdle && !session.isStale {
                    HStack(alignment: .bottom, spacing: 3 * u) {
                        ForEach(0..<3) { i in
                            Text("z")
                                .font(.system(size: (16 + CGFloat(i) * 5) * u, weight: .heavy, design: .rounded))
                                .offset(y: (10 - CGFloat(i) * 5) * u)
                        }
                    }
                    .foregroundStyle(Theme.Palette.ice)
                    .offset(x: 44 * u)
                } else { Color.clear }
            }.frame(height: 28 * u)
            Group {
                if showSprite { RoomSprite(provider: session.provider, dog: dog, step: 0) }
                else { Color.clear }
            }.frame(width: 192 * u, height: 108 * u)
                .scaleEffect(spriteScale)
            VStack(spacing: 1 * u) {
                Text(session.title)
                    .font(.consoleDisplay(size: 19, scale: u, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(caption(session))
                    .consoleMono(13, tracking: 0, scale: u)
                    .foregroundStyle(Theme.Palette.sessionState(status))
            }
            .padding(.horizontal, 10 * u)
            .padding(.vertical, 5 * u)
            .background(Theme.Palette.bar.opacity(0.94), in: RoundedRectangle(cornerRadius: 9 * u))
            .overlay {
                RoundedRectangle(cornerRadius: 9 * u)
                    .strokeBorder(Theme.Palette.provider(session.provider).opacity(0.48), lineWidth: 1)
            }
        }
        .lineLimit(1).frame(width: 264 * u)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Show session details")
    }
}
