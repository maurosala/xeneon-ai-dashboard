import Foundation
import Testing
import DashboardCore
@testable import XeneonAIDashboard

struct RoomTests {
    @Test func fixedProviderAvatars() {
        #expect(RoomAvatar(provider: .claude) == .fox)
        #expect(RoomAvatar(provider: .codex) == .bot)
        #expect(RoomAvatar(provider: .antigravity) == .pilot)
    }

    private let field = RoomField(size: CGSize(width: 840, height: 440), count: 1, scale: 1)
    private func session(_ state: SessionState, ended: Bool = false) -> SessionSnapshot {
        SessionSnapshot(provider: .claude, sessionId: "a", project: "demo", state: state, lastAction: nil,
                        liveness: ended ? .noProcess(since: .now) : .unknown)
    }

    @Test(arguments: [WaitReason.question, .permission, .sandbox, .dialog, .plan])
    func waitingStopsInPlaceUntilWorkResumes(reason: WaitReason) {
        let working = session(.working(since: .now))
        let waiting = session(.waiting(reason, since: .now))
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.movement.sync([working], field: field)
        roster.movement.advance(seconds: 0.05)
        let position = roster.movement.actors[working.id]?.point
        roster.update(from: [working], to: [waiting], visible: [.claude], field: field, time: 12, animated: true)
        for _ in 0..<60 { roster.movement.advance(seconds: 0.05) }
        #expect(position != nil)
        #expect(roster.movement.actors[waiting.id]?.point == position)
        #expect(roster.movement.actors[waiting.id]?.resting == true)
        #expect(roster.movement.actors[waiting.id]?.step == 0)
        #expect(roster.movement.walkers.isEmpty)
        #expect(roster.passages.isEmpty)
        roster.update(from: [waiting], to: [working], visible: [.claude], field: field, time: 15, animated: true)

        #expect(roster.movement.actors[working.id]?.resting == false)
        roster.movement.advance(seconds: 0.05)
        #expect(roster.movement.actors[working.id]?.point != position)
    }

    @Test(arguments: [15, 30, 60, 120])
    func streamAndRoomShareErrorCutoff(minutes: Int) {
        let now = Date.now
        let window = TimeInterval(minutes * 60)
        func failure(_ id: String, age: TimeInterval, background: Bool = false) -> SessionSnapshot {
            SessionSnapshot(provider: .antigravity, sessionId: id, project: "demo",
                            state: .failed(since: now.addingTimeInterval(-age)), lastAction: nil,
                            runsBackgroundCommand: background)
        }
        let recent = failure("recent", age: 12 * 60)
        let people = [recent, failure("inside", age: window - 1), failure("boundary", age: window),
                      failure("older", age: window + 1), failure("background", age: window + 1, background: true),
                      session(.failed(since: now), ended: true)]
        let room = RoomRoster.occupants(people, filter: nil, now: now, minutes: minutes)
        let stream = SessionGroups.make(people, now: now, visibilityWindow: window)
        #expect(Set(stream.errors.map(\.id)) == Set(room.map(\.id)))
        #expect(stream.errors.map(\.sessionId) == ["background", "inside", "recent"])
        #expect(stream.inactive.count == 3)
        #expect(SupervisionPriority.level(of: recent, now: now) == .inactive)
    }

    @Test func roomAndStreamAgreeOnRecentIdleAndOlderAnswers() {
        let now = Date.now
        func ago(_ minutes: Int) -> Date { now.addingTimeInterval(-Double(minutes * 60)) }
        func person(_ id: String, _ state: SessionState, background: Bool = false) -> SessionSnapshot {
            SessionSnapshot(provider: .claude, sessionId: id, project: "demo", state: state, lastAction: nil,
                            runsBackgroundCommand: background)
        }
        let people = [
            person("idle1", .idle(since: ago(8))), person("idle2", .idle(since: ago(9))),
            person("chat", .working(since: ago(16))), person("ready", .ready(since: ago(114))),
            person("boundary", .ready(since: ago(15))), person("waiting", .waiting(.question, since: ago(90))),
            person("unknown", .unknown(since: ago(2))), person("bg", .ready(since: ago(130)), background: true),
            session(.idle(since: now), ended: true)
        ]
        for minutes in [15, 30, 60, 120] {
            let groups = SessionGroups.make(people, now: now, visibilityWindow: Double(minutes * 60))
            let room = RoomRoster.occupants(people, filter: nil, now: now, minutes: minutes)
            #expect(Set(groups.active.map(\.id)) == Set(room.map(\.id)))
            #expect(groups.active.count + groups.inactive.count == people.count)
            #expect(groups.ready.count == (minutes == 15 ? 1 : minutes == 120 ? 3 : 2))
            #expect(groups.headerCounts.contains(SessionCount(.idle, 2)))
            #expect(groups.working.count == 1 && groups.requests.count == 1)
            #expect(groups.inactive.contains(where: { $0.hasEndedProcess }))
        }
    }

    @Test func failureStopsInPlaceUntilWorkResumes() throws {
        let working = session(.working(since: .now))
        let failed = session(.failed(since: .now))
        let motion = RoomMotion(randomSeed: 42)
        motion.sync([working], field: field)
        motion.advance(seconds: 0.05)
        let point = try #require(motion.actors[working.id]?.point)
        motion.sync([failed], field: field)
        #expect(motion.walkers.isEmpty)
        #expect(motion.actors[failed.id]?.step == 0)
        for _ in 0..<240 { motion.advance(seconds: 0.05) }
        #expect(motion.actors[failed.id]?.point == point)
        motion.sync([working], field: field)
        motion.advance(seconds: 0.05)
        #expect(motion.actors[working.id]?.point != point)
    }

    @Test func workingReadyAndUnknownWalkAndTakeBreaksAcrossRefreshes() {
        let start = Date.now
        let states: [SessionState] = [.working(since: start), .working(since: start), .ready(since: start), .idle(since: start),
            .waiting(.question, since: start), .failed(since: start), .unknown(since: start)]
        let people = states.enumerated().map { index, state in
            SessionSnapshot(provider: .claude, sessionId: String(index), project: "demo", state: state, lastAction: nil,
                            runsBackgroundCommand: state.isIdle ? true : nil)
        }
        let motion = RoomMotion(randomSeed: 42)
        let room = RoomField(size: field.size, count: people.count, scale: 1)
        motion.sync(people, field: room)
        let walkers = Set(people.filter { [.working, .ready, .unknown].contains($0.state.statusKind) }.map(\.id))
        #expect(Set(motion.walkers) == walkers)
        var paused = Set<String>(), resumed = Set<String>(), firstStops = Set<Int>()
        for frame in 0..<600 {
            if frame % 20 == 0 { motion.sync(people, field: room) }
            let before = motion.actors
            motion.advance(seconds: 0.05)
            for (id, actor) in motion.actors {
                if !walkers.contains(id) {
                    if actor.distance != 0 || actor.step != 0 || actor.point != before[id]?.point {
                        Issue.record("An idle, waiting or failed session moved")
                        return
                    }
                } else if actor.resting {
                    if paused.insert(id).inserted { firstStops.insert(frame) }
                    if actor.point != before[id]?.point || actor.step != 0 { Issue.record("Moved while resting"); return }
                } else if paused.contains(id), actor.point != before[id]?.point {
                    resumed.insert(id)
                }
            }
        }
        #expect(resumed == walkers)
        #expect(firstStops.count > 1)
    }

    @Test func nonWorkingBreaksLastTwiceAsLongWithoutRestartingOnRefresh() throws {
        let working = session(.working(since: .now))
        let others: [SessionState] = [.ready(since: .now), .unknown(since: .now)]
        for state in others {
            let other = session(state)
            let normal = RoomMotion(randomSeed: 42), slow = RoomMotion(randomSeed: 42)
            normal.sync([working], field: field)
            slow.sync([other], field: field)
            for _ in 0..<300 {
                normal.advance(seconds: 0.05)
                slow.advance(seconds: 0.05)
                if normal.actors[working.id]?.resting == true { break }
            }
            let pause = try #require(normal.actors[working.id]?.remaining)
            #expect((2...5).contains(pause))
            #expect(slow.actors[other.id]?.resting == true)
            #expect(slow.actors[other.id]?.remaining == 2 * pause)
            slow.advance(seconds: 0.05)
            slow.sync([other], field: field)
            #expect(slow.actors[other.id]?.remaining == 2 * pause - 0.05)
            slow.sync([working], field: field)
            #expect(slow.actors[working.id]?.remaining == pause - 0.05)
        }
    }

    @Test func simultaneousStopsKeepExactPositions() {
        let room = RoomField(size: CGSize(width: 1884, height: 548), count: 12, scale: 1)
        func people(_ state: SessionState) -> [SessionSnapshot] {
            (0..<room.count).map {
                SessionSnapshot(provider: .claude, sessionId: String($0), project: "demo", state: state, lastAction: nil)
            }
        }
        let motion = RoomMotion(randomSeed: 42)
        motion.sync(people(.working(since: .now)), field: room)
        for _ in 0..<200 {
            motion.advance(seconds: 0.05)
        }
        let points = motion.actors.mapValues(\.point)
        motion.sync(people(.idle(since: .now)), field: room)
        #expect(points == motion.actors.mapValues(\.point))
        motion.sync(people(.idle(since: .now)).reversed(), field: room)
        #expect(motion.walkers.isEmpty)
        #expect(points == motion.actors.mapValues(\.point))
    }

    @Test func renderUpdatesStopOncePerPauseAndResumeWithWalking() {
        let moving = session(.working(since: .now))
        let motion = RoomMotion(randomSeed: 42)
        motion.sync([moving], field: field)
        var stops = 0
        var resumed = false
        for _ in 0..<400 {
            if resumed { break }
            motion.advance(seconds: 0.05) { _, actor in
                if actor.resting {
                    stops += 1
                    #expect(actor.step == 0)
                } else if stops > 0 {
                    resumed = true
                }
            }
        }
        #expect(stops == 1)
        #expect(resumed)
        motion.sync([session(.idle(since: .now))], field: field)
        motion.advance(seconds: 0.05) { _, _ in Issue.record("Idle avatar rendered again") }
    }

    @Test func idleFreezesMidStrideUntilWorkResumes() throws {
        let moving = session(.working(since: .now))
        let idle = session(.idle(since: .now))
        let motion = RoomMotion(randomSeed: 42)
        motion.sync([moving], field: field)
        for _ in 0..<10 { motion.advance(seconds: 0.05) }
        let before = try #require(motion.actors[moving.id])
        #expect(before.step != 0)
        motion.sync([idle], field: field)
        #expect(motion.walkers.isEmpty)
        for _ in 0..<600 { motion.advance(seconds: 0.05) }
        let still = try #require(motion.actors[idle.id])
        #expect(still.point == before.point)
        #expect(still.distance == before.distance)
        #expect(still.step == 0)
        motion.sync([moving], field: field)
        motion.advance(seconds: 0.05)
        #expect(motion.actors[moving.id]?.point != before.point)
    }

    @Test func onlyClosedSessionsExit() throws {
        let ready = session(.ready(since: .now))
        let ended = session(.ready(since: .now), ended: true)
        #expect(RoomRoster.occupants([ready], filter: nil, now: .now, minutes: 30) == [ready])
        #expect(RoomRoster.occupants([ready], filter: .codex, now: .now, minutes: 30).isEmpty)
        #expect(RoomRoster.occupants([ended], filter: nil, now: .now, minutes: 30).isEmpty)
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.update(from: [ready], to: [], visible: [.claude], field: field, time: 1, animated: true)
        let exit = try #require(roster.passages.first)
        #expect(exit.id == ready.id)
        #expect(exit.finish(in: field) > 3)
        roster.update(from: [], to: [ready], visible: [.claude], field: field, time: 2, animated: true)
        #expect(roster.passages.isEmpty)
    }

    @Test func exitsWalkAtNormalSpeedUntilTheEntireSpriteIsPastTheDoor() throws {
        let room = RoomField(size: CGSize(width: 1884, height: 548), count: 2, scale: 1)
        let people = ["far", "near"].map {
            SessionSnapshot(provider: .claude, sessionId: $0, project: "demo",
                            state: .working(since: .now), lastAction: nil, runsBackgroundCommand: true)
        }
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.movement.sync(people, field: room)
        for _ in 0..<20 { roster.movement.advance(seconds: 0.05) }
        let actors = roster.movement.actors
        roster.movement.spriteOffsets = [people[0].id: -16]
        roster.update(from: people, to: [], visible: [.claude], field: room, time: 12, animated: true)
        try #require(roster.passages.count == 2)
        #expect(roster.passages[0].finish(in: room) > roster.passages[1].finish(in: room))
        for exit in roster.passages {
            let actor = try #require(actors[exit.id])
            let path = exit.route(in: room)
            #expect(exit.origin.x == actor.point.x)
            #expect(exit.origin.y == actor.point.y + (actor.seed == 0 ? -16 : 0))
            #expect(exit.distance == actor.distance)
            let p = path.point(at: exit.speed)
            #expect(abs(hypot(p.x - exit.origin.x, p.y - exit.origin.y) - RoomMotion.Actor.speed(seed: actor.seed, field: room)) < 0.001)
            let crossing = path.point(at: path.approachLength + room.opening.midX - path.approach.x)
            #expect(room.opening.contains(crossing))
            #expect(path.point(at: path.length).x >= room.opening.maxX + 96 * exit.unit - 0.001)
        }
    }

    @Test func doorOpensOnlyNearEachExitAndClosesBetweenDistantWalkers() throws {
        let room = RoomField(size: CGSize(width: 1884, height: 548), count: 2, scale: 1)
        let people = ["far", "near"].map {
            SessionSnapshot(provider: .claude, sessionId: $0, project: "demo", state: .working(since: .now), lastAction: nil)
        }
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.movement.sync(people, field: room)
        roster.update(from: people, to: [], visible: [.claude], field: room, time: 12, animated: true)
        for exit in roster.passages.reversed() {
            let schedule = roster.doorSchedule(in: room)
            #expect(!schedule.open)
            let opening = try #require(schedule.next)
            #expect(opening > exit.start)
            let remaining = exit.route(in: room).approachLength - exit.travelled(at: opening, in: room)
            #expect(abs(remaining - exit.speed * 0.25) < 0.001)
            roster.finishPassages(through: opening, field: room)
            #expect(roster.doorSchedule(in: room).open)
            #expect(roster.doorSchedule(in: room).next == exit.finish(in: room))
            roster.finishPassages(through: exit.finish(in: room), field: room)
        }
        #expect(!roster.doorSchedule(in: room).open)
        #expect(roster.doorSchedule(in: room).next == nil)
    }

    @Test func batchedTicksPreservePathsAndReportEachStopOnce() throws {
        let moving = session(.working(since: .now))
        let single = RoomMotion(randomSeed: 421)
        let batched = RoomMotion(randomSeed: 421)
        for motion in [single, batched] { motion.sync([moving], field: field) }
        var stops = 0, batchedStops = 0
        for _ in 0..<900 {
            for _ in 0..<3 {
                single.advance(seconds: 1.0 / 60) { _, actor in
                    if actor.resting { stops += 1 }
                }
            }
            batched.advance(seconds: 3.0 / 60, steps: 3) { _, actor in
                if actor.resting { batchedStops += 1 }
            }
            let expected = try #require(single.actors[moving.id])
            let actual = try #require(batched.actors[moving.id])
            #expect(actual.point == expected.point)
            #expect(actual.step == expected.step)
            #expect(actual.resting == expected.resting)
        }
        #expect(stops > 0 && batchedStops == stops)
    }

    @Test func randomRoutesDivergeWhilePredictedTurnsMatch() throws {
        let person = session(.working(since: .now))
        let first = RoomMotion(randomSeed: 42)
        let second = RoomMotion(randomSeed: 43)
        first.sync([person], field: field)
        second.sync([person], field: field)
        var predicted = try #require(first.actors[person.id])
        let initialHeading = predicted.bearing
        #expect(initialHeading != second.actors[person.id]?.bearing)
        var turned = false
        for _ in 0..<360 {
            let previous = predicted.bearing
            predicted.advance(seconds: 1.0 / 60, field: field, bounds: field.bounds)
            first.advance(seconds: 1.0 / 60)
            if abs(previous - predicted.bearing) > 0.001 && abs(previous - predicted.bearing) < 0.06 { turned = true }
            #expect(first.actors[person.id]?.point == predicted.point)
        }
        #expect(turned)
    }

    @Test func restoredCrowdSpreadsOutWithoutEnteringThroughTheDoor() {
        let start = Date.now
        let people = (0..<61).map {
            SessionSnapshot(provider: .antigravity, sessionId: String($0), project: "demo",
                            state: .ready(since: start.addingTimeInterval(-3600)), lastAction: nil)
        }
        let fresh = session(.working(since: start.addingTimeInterval(1)))
        #expect(RoomRoster.arrivals(people + [fresh], knownIDs: [], openedAt: start) == [fresh.id])
        #expect(RoomRoster.arrivals([fresh], knownIDs: [fresh.id], openedAt: start).isEmpty)
        let size = CGSize(width: 1884, height: 548)
        let room = RoomField(size: size, count: people.count, scale: 1)
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.update(from: [], to: people, visible: [.antigravity],
                      field: RoomField(size: size, count: 0, scale: 1), time: 0, animated: true,
                      arrivals: RoomRoster.arrivals(people, knownIDs: [], openedAt: start))
        #expect(roster.passages.isEmpty)
        let bounds = room.bounds
        for second in 1...120 {
            for _ in 0..<30 { roster.movement.advance(seconds: 1.0 / 30) }
            var cells = [Int](repeating: 0, count: 18)
            for actor in roster.movement.actors.values {
                let col = min(5, Int((actor.point.x - bounds.minX) * 6 / bounds.width))
                let row = min(2, Int((actor.point.y - bounds.minY) * 3 / bounds.height))
                cells[row * 6 + col] += 1
            }
            #expect(cells.filter { $0 > 0 }.count >= 14, "At second \(second): \(cells)")
            #expect((cells.max() ?? 0) <= 12, "At second \(second): \(cells)")
        }
    }

    @Test func newSessionEntersThenContinuesFromDoor() throws {
        let person = session(.working(since: .now))
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.update(from: [], to: [person], visible: [.claude], field: field, time: 10,
                      animated: true, arrivals: [person.id])
        let entry = try #require(roster.passages.first)
        #expect(entry.entering)
        #expect(roster.doorSchedule(in: field).open)
        let path = entry.route(in: field)
        #expect(path.point(at: path.length).x > field.opening.maxX)
        roster.movement.advance(seconds: 0.05)
        #expect(roster.movement.actors[person.id]?.distance == 0)
        roster.update(from: [person], to: [person], visible: [.claude], field: field, time: 11, animated: true)
        #expect(roster.passages.count == 1)
        roster.finishPassages(through: entry.finish(in: field), field: field)
        #expect(roster.passages.isEmpty)
        #expect(roster.movement.actors[person.id]?.point == entry.origin)
        roster.movement.advance(seconds: 0.05)
        let actor = try #require(roster.movement.actors[person.id])
        #expect(actor.point.x < entry.origin.x)
        #expect(actor.distance > path.length / field.unit)
    }

    @Test func filterAndReducedMotionSkipEntry() {
        let person = session(.idle(since: .now))
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.update(from: [], to: [person], visible: [.claude], field: field, time: 1, animated: true)
        #expect(roster.passages.isEmpty)
        roster.update(from: [], to: [person], visible: [.claude], field: field, time: 2, animated: false, arrivals: [person.id])
        #expect(roster.passages.isEmpty)
    }

    @Test func stepFrequencyIsIndependentOfOccupancy() {
        for n in [1, 12, 24, 60, 120] {
            let room = RoomField(size: CGSize(width: 1884, height: 548), count: n, scale: 1)
            for seed in 0..<4 {
                let speed = RoomMotion.Actor.speed(seed: seed, field: room)
                #expect(abs(speed / room.unit - Double(92 + seed * 9)) < 0.001)
            }
        }
    }

    @Test func perspectiveFollowsTheFloorAndClampsOutsideIt() {
        for count in [1, 10, 61] {
            let room = RoomField(size: CGSize(width: 1884, height: 548), count: count, scale: 1)
            let floor = room.bounds
            #expect(room.perspective(atY: floor.minY) == 0.80)
            #expect(abs(room.perspective(atY: floor.midY) - 0.90) < 0.0001)
            #expect(room.perspective(atY: floor.maxY) == 1)
            #expect(room.perspective(atY: 0) == 0.80)
            #expect(room.perspective(atY: room.size.height) == 1)
        }
    }

    @Test func rightDoorIsOutsideTheWalkingArea() {
        for size in [CGSize(width: 1884, height: 548), CGSize(width: 940, height: 260), CGSize(width: 240, height: 620)] {
            let room = RoomField(size: size, count: 8, scale: 1)
            #expect(room.doorway.contains(room.door))
            #expect(room.doorway.minX > room.bounds.maxX + 132 * room.unit)
            #expect(room.doorway.minY > room.wall)
            #expect(room.doorway.maxY < size.height)
            #expect(room.doorway.maxX <= size.width)
        }
    }

    @Test func spawnLeavesSpaceForLabels() {
        for size in [CGSize(width: 1880, height: 550), CGSize(width: 240, height: 620)] {
            for n in [1, 2, 5, 11, 24] {
                let grid = RoomField(size: size, count: n, scale: 1)
                if size.width == 1880 && n <= 5 { #expect(grid.unit >= 1) }
                for index in 0..<n {
                    let point = grid.spawn(index)
                    for earlier in 0..<index {
                        let other = grid.spawn(earlier)
                        #expect(abs(point.x - other.x) >= 264 * grid.unit || abs(point.y - other.y) >= 220 * grid.unit)
                    }
                    #expect(point.x >= grid.unit * 132 && point.x <= size.width - grid.unit * 132)
                    #expect(point.y >= grid.wall + grid.unit * 110 && point.y <= size.height - grid.unit * 110)
                }
            }
        }
    }

    @Test func crossesFloorWithinWalls() {
        for n in [1, 5, 11, 24] {
            let room = RoomField(size: CGSize(width: 1884, height: 548), count: n, scale: 1)
            let people = (0..<n).map { index in
                SessionSnapshot(provider: .codex, sessionId: String(index), project: "demo",
                                state: index % 3 == 1 ? .idle(since: .now) : .working(since: .now),
                                lastAction: nil)
            }
            let movement = RoomMotion(randomSeed: 42)
            movement.sync(people, field: room)
            var travelled = 0.0
            for _ in 0..<Int(3600 / min(1, room.unit)) {
                movement.advance(seconds: 1.0 / 30)
                let points = people.compactMap { movement.actors[$0.id]?.point }
                guard points.count == n else { Issue.record("Missing actor"); return }
                travelled = max(travelled, points[0].x - room.spawn(0).x)
                let bounds = room.bounds
                if points.contains(where: {
                    $0.x < bounds.minX || $0.x > bounds.maxX || $0.y < bounds.minY || $0.y > bounds.maxY
                }) {
                    Issue.record("Walker left the floor")
                    return
                }
            }
            if n == 1 { #expect(travelled > room.size.width * 0.32) }
            if n > 1 { #expect(travelled > room.size.width * 0.65) }
            if n > 1 { #expect(movement.actors[people[1].id]?.point == room.spawn(1)) }
        }
    }

    @Test func inactivityCutoffProtectsActiveSessions() {
        let start = Date(timeIntervalSince1970: 10000)
        let now = start.addingTimeInterval(1800)
        func shown(_ snapshot: SessionSnapshot, minutes: Int = 30) -> Bool {
            !RoomRoster.occupants([snapshot], filter: nil, now: now, minutes: minutes).isEmpty
        }
        for state in [SessionState.idle(since: start), .ready(since: start), .failed(since: start), .unknown(since: start)] {
            #expect(!shown(session(state)))
            #expect(shown(session(state), minutes: 60))
        }
        #expect(shown(session(.ready(since: start.addingTimeInterval(1)))))
        #expect(shown(session(.working(since: start))))
        #expect(shown(session(.waiting(.question, since: start))))
        #expect(shown(SessionSnapshot(provider: .claude, sessionId: "bg", project: "demo",
                                      state: .idle(since: start), lastAction: nil, runsBackgroundCommand: true)))
    }

    @Test func expiredResultStaysHiddenUntilActivityResumes() {
        let start = Date(timeIntervalSince1970: 10000)
        let later = start.addingTimeInterval(AppConstants.finishedWaitExpiry)
        var machine = SessionStateMachine()
        machine.apply(SessionEvent(provider: .claude, sessionId: "a", project: "demo", timestamp: start, kind: .stopped))
        let snapshots = machine.snapshots(at: later)
        #expect(snapshots.first?.state.isIdle == true)
        #expect(RoomRoster.occupants(snapshots, filter: nil, now: later, minutes: 30).isEmpty)
        machine.apply(SessionEvent(provider: .claude, sessionId: "a", project: "demo", timestamp: later, kind: .promptSubmitted))
        #expect(RoomRoster.occupants(machine.snapshots(at: later), filter: nil, now: later, minutes: 30).count == 1)
    }

    @Test func hiddenAndStillSkipExit() {
        let ready = session(.ready(since: .now))
        var roster = RoomRoster(movement: RoomMotion(randomSeed: 42))
        roster.update(from: [ready], to: [], visible: [], field: field, time: 1, animated: true)
        #expect(roster.passages.isEmpty)
        roster.update(from: [ready], to: [], visible: [.claude], field: field, time: 1, animated: false)
        #expect(roster.passages.isEmpty)
    }
}
