import Foundation
import Testing
@testable import DashboardCore

@Test func appearingRequestIsFreshOnlyInsideTheArrivalWindow() {
    let now = consoleT0
    let recent = session(.claude, "a", .waiting(.permission, since: now.addingTimeInterval(-HUDTiming.arrivalWindow)))
    let old = session(.claude, "b", .waiting(.question, since: now.addingTimeInterval(-HUDTiming.arrivalWindow - 1)))
    let working = session(.claude, "c", .working(since: now))
    #expect(RequestArrival.isFresh(recent, now: now))
    #expect(!RequestArrival.isFresh(old, now: now))
    #expect(!RequestArrival.isFresh(working, now: now))
}

@Test func onlyBecomingARequestIsAnArrival() {
    #expect(RequestArrival.didArrive(from: .working, to: .awaitingApproval))
    #expect(RequestArrival.didArrive(from: .ready, to: .awaitingAnswer))
    #expect(!RequestArrival.didArrive(from: .awaitingAnswer, to: .awaitingApproval))
    #expect(!RequestArrival.didArrive(from: .awaitingApproval, to: .working))
    #expect(!RequestArrival.didArrive(from: .idle, to: .working))
}

@Test func detailKindIgnoresRefreshesButSeesSelectionAndRequestChanges() {
    let working = session(.claude, "a", .working(since: consoleT0))
    let later = session(.claude, "a", .working(since: consoleT0.addingTimeInterval(30)))
    let asking = session(.claude, "a", .waiting(.permission, since: consoleT0.addingTimeInterval(60)))
    let other = session(.codex, "a", .working(since: consoleT0))
    #expect(DetailContent.session(working).kind == DetailContent.session(later).kind)
    #expect(DetailContent.session(working).kind != DetailContent.session(asking).kind)
    #expect(DetailContent.session(asking).kind == .request(sessionID: asking.id))
    #expect(DetailContent.session(working).kind != DetailContent.session(other).kind)
    #expect(DetailContent.statistics.kind == .statistics)
    #expect(DetailContent.noProviders.kind == .noProviders)
}
