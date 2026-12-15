import Foundation
import Testing
@testable import DashboardCore

/// Which Codex threads are asked again for their name, so a rename made in Codex reaches the dashboard: pure rules.
struct ThreadNameRefreshTests {
    /// Every candidate is due at every round, sorted.
    @Test func candidatesAreDueAtEveryRound() {
        var refresh = ThreadNameRefresh(limit: 8)
        let first = refresh.due(["b", "a"])
        let second = refresh.due(["b", "a"])
        #expect(first == ["a", "b"])
        #expect(second == ["a", "b"])
    }

    /// An answer is a change only when it differs from the last one recorded: an unknown thread's first answer is one.
    @Test func onlyADifferentNameIsAChange() {
        var refresh = ThreadNameRefresh(limit: 8)
        let answers: [String?] = ["Proquot", "Proquot", "Proqot", nil, "  "]
        let changes = answers.map { refresh.record("t", name: $0) }
        #expect(changes == [true, false, true, true, false])
    }

    /// A thread no longer held is forgotten: if it comes back, its first answer is a change again.
    @Test func threadsNoLongerHeldAreForgotten() {
        var refresh = ThreadNameRefresh(limit: 8)
        _ = refresh.record("t", name: "Proqot")
        _ = refresh.due(["other"])
        let changed = refresh.record("t", name: "Proqot")
        #expect(changed)
    }

    /// A stopped thread (its exchange broke, or its answer will not change) is never due again.
    @Test func stoppedThreadsAreNotDue() {
        var refresh = ThreadNameRefresh(limit: 8)
        refresh.stop("t")
        let due = refresh.due(["t", "u"])
        #expect(due == ["u"])
    }
}
