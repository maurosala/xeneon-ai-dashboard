import Foundation
import Testing
import DashboardCore
@testable import XeneonAIDashboard

@Suite struct RoomAudit {
    @Test func backgroundTaskChangesDuringEntry() throws {
        let field = RoomField(size: CGSize(width: 1884, height: 548), count: 1, scale: 1)
        var roster = RoomRoster()
        func session(_ dog: Bool) -> SessionSnapshot {
            SessionSnapshot(provider: .claude, sessionId: "a", project: "demo", state: .working(since: .now), lastAction: nil, runsBackgroundCommand: dog)
        }
        let first = session(false), current = session(true)
        roster.update(from: [], to: [first], visible: [.claude], field: field, time: 0, animated: true, arrivals: [first.id])
        roster.update(from: [first], to: [current], visible: [.claude], field: field, time: 1, animated: true)
        let entry = try #require(roster.passages.first)
        try #require(entry.entering && entry.finish(in: field) > 1)
        #expect(entry.session.runsBackgroundCommand == true)
        roster.update(from: [current], to: [first], visible: [.claude], field: field, time: 1.01, animated: true)
        #expect(roster.passages.first?.session.runsBackgroundCommand == false)
        #expect(roster.passages.first?.start == entry.start)
    }

    @Test func shrinkDuringExit() throws {
        let wide = RoomField(size: CGSize(width: 1884, height: 548), count: 2, scale: 1)
        let narrow = RoomField(size: CGSize(width: 500, height: 548), count: 1, scale: 1)
        let people = ["a","b"].map { SessionSnapshot(provider: .claude, sessionId: $0, project: "demo", state: .working(since: .now), lastAction: nil) }
        var roster = RoomRoster()
        roster.movement.sync(people, field: wide)
        roster.update(from: people, to: [people[0]], visible: [.claude], field: wide, time: 0, animated: true)
        let trip = try #require(roster.passages.first)
        let route = trip.route(in: narrow)
        #expect(route.origin.x < narrow.opening.minX)
        #expect(route.length > 0)
        #expect(trip.finish(in: narrow) == trip.finish(in: wide))
        let halfway = trip.travelled(at: trip.finish(in: wide) / 2, in: narrow)
        #expect(abs(halfway - route.length / 2) < 0.001)
        #expect(route.point(at: route.length).x > narrow.opening.maxX)
        #expect(trip.finish(in: narrow) >= trip.start)
    }
}
