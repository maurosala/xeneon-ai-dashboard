import Foundation
import Testing
@testable import DashboardCore

/// When a provider is asked again for a session title (I1, M1, M3): pure rules, no clock but the one passed.
struct TitleLookupLedgerTests {
    private let t0 = Date(timeIntervalSince1970: 1_796_895_000)

    // MARK: Codex (I1, M1)

    /// I1: a null name does not settle the id: it is asked again on the next poll.
    @Test func codexNullNameIsAskedAgainOnTheNextPoll() {
        var ledger = TitleLookupLedger(policy: .codexThreadNames)
        #expect(ledger.due(["t"], now: t0) == ["t"])
        ledger.answeredEmpty("t", at: t0)
        #expect(ledger.due(["t"], now: t0.addingTimeInterval(60)) == ["t"])
    }

    /// I1: at most `codexThreadNameMaxEmptyAnswers` null answers per id.
    @Test func codexStopsAfterTheAttemptCap() {
        var ledger = TitleLookupLedger(policy: .codexThreadNames)
        var asked = 0
        for poll in 0..<10 {
            let now = t0.addingTimeInterval(Double(poll) * 30)
            for id in ledger.due(["t"], now: now) {
                asked += 1
                ledger.answeredEmpty(id, at: now)
            }
        }
        #expect(asked == AppConstants.codexThreadNameMaxEmptyAnswers)
        #expect(AppConstants.codexThreadNameMaxEmptyAnswers == 5)
    }

    /// I1: nothing is asked once the id was first seen more than `titleLookupWindow` ago, however few attempts.
    @Test func codexStopsTenMinutesAfterFirstSight() {
        var ledger = TitleLookupLedger(policy: .codexThreadNames)
        #expect(ledger.due(["t"], now: t0) == ["t"])
        ledger.answeredEmpty("t", at: t0)
        #expect(ledger.due(["t"], now: t0.addingTimeInterval(AppConstants.titleLookupWindow)) == ["t"])
        #expect(ledger.due(["t"], now: t0.addingTimeInterval(AppConstants.titleLookupWindow + 1)).isEmpty)
        #expect(AppConstants.titleLookupWindow == 600)
        // An id first seen later has its own window.
        #expect(ledger.due(["u"], now: t0.addingTimeInterval(AppConstants.titleLookupWindow + 1)) == ["u"])
    }

    /// I1: a name (or an RPC error answer) ends the asking.
    @Test func codexNameOrRPCErrorSettles() {
        var ledger = TitleLookupLedger(policy: .codexThreadNames)
        #expect(ledger.due(["named", "missing", "unnamed"], now: t0) == ["missing", "named", "unnamed"])
        ledger.settle("named")
        ledger.settle("missing")
        ledger.answeredEmpty("unnamed", at: t0)
        #expect(ledger.due(["named", "missing", "unnamed"], now: t0.addingTimeInterval(60)) == ["unnamed"])
    }

    /// M1: non-RPC failures (timeout, exit, oversized line) count apart; the second settles the id.
    @Test func codexSettlesAfterTwoExchangeFailures() {
        var ledger = TitleLookupLedger(policy: .codexThreadNames)
        #expect(ledger.due(["t"], now: t0) == ["t"])
        ledger.failed("t", at: t0)
        #expect(ledger.due(["t"], now: t0.addingTimeInterval(60)) == ["t"])
        ledger.failed("t", at: t0.addingTimeInterval(60))
        #expect(ledger.due(["t"], now: t0.addingTimeInterval(120)).isEmpty)
        #expect(AppConstants.codexThreadNameMaxFailures == 2)
    }

    /// Bounded: the settled ids and the ids being asked are each kept at most `limit`, the oldest forgotten first.
    @Test func ledgerStaysBounded() {
        var ledger = TitleLookupLedger(policy: TitleLookupPolicy(
            minimumInterval: 0, window: 600, maxEmptyAnswers: nil, maxFailures: nil, limit: 2
        ))
        _ = ledger.due(["a", "b", "c"], now: t0)
        #expect(ledger.trackedCount <= 2)
        for id in ["a", "b", "c"] { ledger.settle(id) }
        #expect(ledger.settledCount == 2)
    }

    /// Minor 2: an id added in this call is never evicted by this call: the eviction takes an id from an earlier
    /// call, even one first seen at the same time, and every id returned stays tracked (its answer is not lost).
    @Test func evictionNeverTakesAnIdAddedInTheSameCall() {
        let policy = TitleLookupPolicy(minimumInterval: 0, window: 600, maxEmptyAnswers: 1, maxFailures: nil, limit: 2)
        for _ in 0..<20 {
            var ledger = TitleLookupLedger(policy: policy)
            #expect(ledger.due(["x"], now: t0) == ["x"])
            #expect(ledger.due(["y", "z"], now: t0) == ["y", "z"])
            #expect(ledger.trackedCount == 2)
            // Both answered once (the cap): neither is asked again, so both were still tracked.
            ledger.answeredEmpty("y", at: t0)
            ledger.answeredEmpty("z", at: t0)
            #expect(ledger.due(["y", "z"], now: t0.addingTimeInterval(1)).isEmpty)
        }
        // More new ids than room: the extra ones wait for a later call instead of evicting this call's.
        var ledger = TitleLookupLedger(policy: policy)
        #expect(ledger.due(["a", "b", "c"], now: t0) == ["a", "b"])
        #expect(ledger.trackedCount == 2)
    }

    // MARK: Antigravity (M3)

    /// M3: an untitled id is read again at most every `antigravityTitleLookupInterval`, never past the window.
    @Test func antigravityRereadsAtMostEvery45Seconds() {
        var ledger = TitleLookupLedger(policy: .antigravityTitles)
        #expect(AppConstants.antigravityTitleLookupInterval == 45)
        #expect(ledger.due(["a"], now: t0) == ["a"])
        ledger.answeredEmpty("a", at: t0)
        #expect(ledger.due(["a"], now: t0.addingTimeInterval(5)).isEmpty)
        #expect(ledger.due(["a"], now: t0.addingTimeInterval(44)).isEmpty)
        #expect(ledger.due(["a"], now: t0.addingTimeInterval(45)) == ["a"])
        ledger.answeredEmpty("a", at: t0.addingTimeInterval(45))
        // No attempt cap: only the window ends it.
        var now = t0.addingTimeInterval(45)
        while now.timeIntervalSince(t0) + 45 <= AppConstants.titleLookupWindow {
            now = now.addingTimeInterval(45)
            #expect(ledger.due(["a"], now: now) == ["a"])
            ledger.answeredEmpty("a", at: now)
        }
        #expect(ledger.due(["a"], now: t0.addingTimeInterval(AppConstants.titleLookupWindow + 45)).isEmpty)
    }
}
