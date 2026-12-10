import Foundation
import Testing
@testable import DashboardCore

private let choice = consoleT0
private let now = consoleT0.addingTimeInterval(300)
private func after(_ seconds: Double) -> Date { choice.addingTimeInterval(seconds) }
private func request(_ provider: Provider = .codex, _ id: String = "ask", since: Date) -> SessionSnapshot {
    session(provider, id, .waiting(.permission, since: since))
}

@Test func requestBeforeChoiceIsNotUnseen() {
    let attention = RequestAttention(lastChoiceAt: choice)
    #expect(attention.unseen(in: [request(since: after(-60))], shown: nil, now: now).isEmpty)
    #expect(attention.unseen(in: [request(since: choice)], shown: nil, now: now).isEmpty, "at the choice: already seen")
}

@Test func requestAfterChoiceIsUnseen() {
    let attention = RequestAttention(lastChoiceAt: choice)
    let fresh = request(since: after(60))
    let work = session(.claude, "work", .working(since: after(90)))
    let ready = session(.claude, "done", .ready(since: after(90)))
    #expect(attention.unseen(in: [fresh, work, ready], shown: nil, now: now) == [fresh.id], "only P0 counts")
}

@Test func shownRequestIsNotUnseen() {
    let attention = RequestAttention(lastChoiceAt: choice)
    let fresh = request(since: after(60))
    let other = request(.antigravity, "other", since: after(30))
    #expect(attention.unseen(in: [fresh, other], shown: fresh.id, now: now) == [other.id])
}

@Test func resolvedRequestDropsOut() {
    let attention = RequestAttention(lastChoiceAt: choice)
    #expect(attention.unseen(in: [request(since: after(60))], shown: nil, now: now).count == 1)
    let answered = session(.codex, "ask", .working(since: after(120)))
    #expect(attention.unseen(in: [answered], shown: nil, now: now).isEmpty)
    var gone = request(since: after(60))
    gone.liveness = .noProcess(since: after(120))
    #expect(attention.unseen(in: [gone], shown: nil, now: now).isEmpty, "an ended process is P5, not a request")
}

@Test func choiceClearsUnseen() {
    var attention = RequestAttention(lastChoiceAt: choice)
    let sessions = [request(since: after(60)), request(.claude, "two", since: after(90))]
    #expect(attention.unseen(in: sessions, shown: nil, now: now).count == 2)
    attention.userChose(at: after(120))
    #expect(attention.lastChoiceAt == after(120))
    #expect(attention.unseen(in: sessions, shown: nil, now: now).isEmpty)
    let later = request(.antigravity, "three", since: after(180))
    #expect(attention.unseen(in: sessions + [later], shown: nil, now: now) == [later.id])
}

@Test func hiddenProviderNeverUnseen() {
    let attention = RequestAttention(lastChoiceAt: choice)
    let hidden = request(.codex, "hidden", since: after(60))
    let visible = request(.claude, "visible", since: after(60))
    let projected = VisibleProjection.project(consoleState([hidden, visible]), visible: [.claude, .antigravity])
    #expect(!projected.sessions.contains { $0.id == hidden.id }, "the caller passes projected sessions")
    #expect(attention.unseen(in: projected.sessions, shown: nil, now: now) == [visible.id])
}

@Test func activeOnlyOutsideVisibleAuto() {
    #expect(!RequestAttention.isActive(mode: .follow, isDetailVisible: true), "AUTO on screen is already supervising")
    #expect(RequestAttention.isActive(mode: .follow, isDetailVisible: false), "detail closed: the top bar warns")
    for mode in [DetailMode.pinned(sessionID: "a"), .overview, .statistics] {
        #expect(RequestAttention.isActive(mode: mode, isDetailVisible: true))
        #expect(RequestAttention.isActive(mode: mode, isDetailVisible: false))
    }
}
