import Foundation
import Testing
@testable import DashboardCore

private let launch = consoleT0
private let now = consoleT0.addingTimeInterval(300)
private func after(_ seconds: Double) -> Date { launch.addingTimeInterval(seconds) }
private func request(_ provider: Provider = .codex, _ id: String = "ask", since: Date) -> SessionSnapshot {
    session(provider, id, .waiting(.permission, since: since))
}

/// The requests already waiting when the dashboard started were in front of the user: none is new.
@Test func requestBeforeLaunchIsNotUnseen() {
    let attention = RequestAttention(launchedAt: launch)
    #expect(attention.unseen(in: [request(since: after(-60))], shown: nil, now: now).isEmpty)
    #expect(attention.unseen(in: [request(since: launch)], shown: nil, now: now).isEmpty, "at launch: already seen")
}

@Test func requestAfterLaunchIsUnseen() {
    let attention = RequestAttention(launchedAt: launch)
    let fresh = request(since: after(60))
    let work = session(.claude, "work", .working(since: after(90)))
    let ready = session(.claude, "done", .ready(since: after(90)))
    #expect(attention.unseen(in: [fresh, work, ready], shown: nil, now: now) == [fresh.id], "only P0 counts")
}

@Test func shownRequestIsNotUnseen() {
    let attention = RequestAttention(launchedAt: launch)
    let fresh = request(since: after(60))
    let other = request(.antigravity, "other", since: after(30))
    #expect(attention.unseen(in: [fresh, other], shown: fresh.id, now: now) == [other.id])
}

@Test func resolvedRequestDropsOut() {
    let attention = RequestAttention(launchedAt: launch)
    #expect(attention.unseen(in: [request(since: after(60))], shown: nil, now: now).count == 1)
    let answered = session(.codex, "ask", .working(since: after(120)))
    #expect(attention.unseen(in: [answered], shown: nil, now: now).isEmpty)
    var gone = request(since: after(60))
    gone.liveness = .noProcess(since: after(120))
    #expect(attention.unseen(in: [gone], shown: nil, now: now).isEmpty, "an ended process is P5, not a request")
}

/// A choice marks as seen exactly the requests on screen at that moment; one that arrives later is new.
@Test func choiceClearsTheRequestsWaitingThen() {
    var attention = RequestAttention(launchedAt: launch)
    let sessions = [request(since: after(60)), request(.claude, "two", since: after(90))]
    #expect(attention.unseen(in: sessions, shown: nil, now: now).count == 2)
    attention.userChose(seeing: sessions + [session(.claude, "work", .working(since: after(10)))], now: now)
    #expect(attention.seen == Set(sessions.map(RequestKey.init)), "only the P0 ones are recorded")
    #expect(attention.unseen(in: sessions, shown: nil, now: now).isEmpty)
    let later = request(.antigravity, "three", since: after(180))
    #expect(attention.unseen(in: sessions + [later], shown: nil, now: now) == [later.id])
}

/// A request whose wait began just before the choice, but which the state did not show yet, is still new: it was
/// not on screen when the user chose.
@Test func requestNotShownAtChoiceStaysUnseenEvenIfOlder() {
    var attention = RequestAttention(launchedAt: launch)
    let onScreen = request(.claude, "seen", since: after(60))
    attention.userChose(seeing: [onScreen], now: after(120))
    let lateArrival = request(.codex, "late", since: after(119))
    #expect(attention.unseen(in: [onScreen, lateArrival], shown: nil, now: now) == [lateArrival.id])
}

/// A session that asks again after a choice (a new wait, another `since`) has a new request.
@Test func newWaitOfSeenSessionIsUnseen() {
    var attention = RequestAttention(launchedAt: launch)
    let first = request(since: after(60))
    attention.userChose(seeing: [first], now: after(90))
    #expect(attention.unseen(in: [first], shown: nil, now: now).isEmpty)
    let again = request(since: after(200))
    #expect(attention.unseen(in: [again], shown: nil, now: now) == [again.id])
}

/// A choice replaces the recorded set: a request seen at an older choice and gone since is forgotten.
@Test func choiceReplacesTheSeenSet() {
    var attention = RequestAttention(launchedAt: launch)
    attention.userChose(seeing: [request(since: after(60))], now: after(90))
    attention.userChose(seeing: [], now: after(120))
    #expect(attention.seen.isEmpty)
}

@Test func hiddenProviderNeverUnseen() {
    var attention = RequestAttention(launchedAt: launch)
    let hidden = request(.codex, "hidden", since: after(60))
    let visible = request(.claude, "visible", since: after(60))
    let projected = VisibleProjection.project(consoleState([hidden, visible]), visible: [.claude, .antigravity])
    #expect(!projected.sessions.contains { $0.id == hidden.id }, "the caller passes projected sessions")
    #expect(attention.unseen(in: projected.sessions, shown: nil, now: now) == [visible.id])
    attention.userChose(seeing: projected.sessions, now: now)
    #expect(attention.seen == [RequestKey(visible)], "a hidden request is never recorded either")
}

@Test func activeOnlyOutsideVisibleAuto() {
    #expect(!RequestAttention.isActive(mode: .follow, isDetailVisible: true), "AUTO on screen is already supervising")
    #expect(RequestAttention.isActive(mode: .follow, isDetailVisible: false), "detail closed: the top bar warns")
    for mode in [DetailMode.pinned(sessionID: "a"), .overview, .statistics] {
        #expect(RequestAttention.isActive(mode: mode, isDetailVisible: true))
        #expect(RequestAttention.isActive(mode: mode, isDetailVisible: false))
    }
}

/// The NEW glow plays once per request (session and wait start): a rebuilt row does not claim it again, a new wait
/// of the same session does. The memory is bounded.
@Test func highlightClaimedOncePerRequest() {
    var highlights = RequestHighlights()
    let first = RequestKey(request(since: after(60)))
    let firstClaim = highlights.claim(first)
    let rebuiltClaim = highlights.claim(first)
    let newWaitClaim = highlights.claim(RequestKey(request(since: after(200))))
    #expect(firstClaim)
    #expect(!rebuiltClaim, "the row was rebuilt: no second glow")
    #expect(newWaitClaim, "a new wait glows")

    var bounded = RequestHighlights(limit: 2)
    let keys = (0..<3).map { RequestKey(request(since: after(Double($0)))) }
    let claims = keys.map { bounded.claim($0) }
    let forgottenClaim = bounded.claim(keys[0])
    let keptClaim = bounded.claim(keys[2])
    #expect(claims == [true, true, true])
    #expect(forgottenClaim, "the oldest was forgotten")
    #expect(!keptClaim)
}
