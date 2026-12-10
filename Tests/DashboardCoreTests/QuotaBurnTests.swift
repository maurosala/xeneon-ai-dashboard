import Foundation
import Testing
@testable import DashboardCore

struct QuotaBurnTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func sample(_ used: Double, minutesAgo: Double, window: LimitWindowKind = .fiveHour) -> QuotaSample {
        QuotaSample(provider: .claude, window: window, usedPercent: used,
                    observedAt: now.addingTimeInterval(-minutesAgo * 60))
    }

    @Test func steadyBurnGivesCurrentRate() {
        let burn = QuotaBurn.make(samples: [sample(10, minutesAgo: 30), sample(15, minutesAgo: 15), sample(20, minutesAgo: 0)], now: now)
        #expect(burn.current == 20)
    }

    @Test func resetIntervalCountsAsZero() {
        let burn = QuotaBurn.make(samples: [sample(80, minutesAgo: 20), sample(3, minutesAgo: 10), sample(8, minutesAgo: 0)], now: now)
        #expect(burn.current == 15)
    }

    @Test func fewerThanTwoRecentSamplesGivesNoCurrent() {
        let burn = QuotaBurn.make(samples: [sample(10, minutesAgo: 40), sample(12, minutesAgo: 5)], now: now)
        #expect(burn.current == nil)
    }

    @Test func bucketsAreOldestFirstWithGapsAsNil() {
        let burn = QuotaBurn.make(samples: [sample(10, minutesAgo: 19), sample(11, minutesAgo: 9), sample(12, minutesAgo: 1)], now: now)
        #expect(burn.buckets.count == AppConstants.burnBucketCount)
        #expect(burn.buckets[0...15].allSatisfy { $0 == nil })
        #expect(burn.buckets[16] != nil)
        #expect(burn.buckets[17] != nil)
    }

    @Test func unsortedInputIsSorted() {
        let ordered = [sample(10, minutesAgo: 30), sample(15, minutesAgo: 15), sample(20, minutesAgo: 5), sample(21, minutesAgo: 1)]
        let shuffled = [ordered[2], ordered[0], ordered[3], ordered[1]]
        #expect(QuotaBurn.make(samples: shuffled, now: now) == QuotaBurn.make(samples: ordered, now: now))
    }

    @Test func filterRejectsOlderAndNearDuplicates() {
        let last = sample(30, minutesAgo: 10)
        let older = QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 31, observedAt: last.observedAt.addingTimeInterval(-5))
        let near = QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 30, observedAt: last.observedAt.addingTimeInterval(30))
        let later = QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 30, observedAt: last.observedAt.addingTimeInterval(90))
        #expect(!QuotaSampleFilter.accepts(older, after: last))
        #expect(!QuotaSampleFilter.accepts(near, after: last))
        #expect(QuotaSampleFilter.accepts(later, after: last))
        #expect(QuotaSampleFilter.accepts(older, after: nil))
    }

    /// A card shows the burn of the ring's window, none when the shown window has no burn, and none for a window
    /// that has not started even with samples left from the window before ("—").
    @Test func shownBurnFollowsTheRingWindow() {
        let burn = QuotaBurn.make(samples: [sample(10, minutesAgo: 20), sample(14, minutesAgo: 0)], now: now)
        let burns: [LimitWindowKind: QuotaBurn] = [.fiveHour: burn]
        let reset = now.addingTimeInterval(3600)
        #expect(QuotaBurn.shown(in: burns, kind: .fiveHour, window: .official(14, resetsAt: reset)) == burn)
        #expect(QuotaBurn.shown(in: burns, kind: .weekly, window: .official(40, resetsAt: reset)) == nil)
        #expect(QuotaBurn.shown(in: nil, kind: .fiveHour, window: .official(14, resetsAt: reset)) == nil)
        #expect(QuotaBurn.shown(in: burns, kind: .fiveHour, window: .notYetUsed(0)) == nil)
        #expect(QuotaBurn.shown(in: burns, kind: .fiveHour, window: .estimated(14, resetsAt: reset)) == burn)
        #expect(QuotaBurn.shown(in: burns, kind: .fiveHour, window: .resetSinceObserved(resetsAt: reset)) == nil)
        #expect(QuotaBurn.shown(in: burns, kind: .fiveHour, window: .unavailable(recentEffectiveTokens: 0)) == nil)
    }

    /// Only the chart span matters: older samples, except the one just before the cutoff, change nothing.
    @Test func samplesOlderThanTheChartSpanDoNotChangeTheResult() {
        let span = AppConstants.burnChartSpan / 60
        let kept = [sample(10, minutesAgo: span + 5), sample(20, minutesAgo: 60), sample(30, minutesAgo: 0)]
        let withOld = [sample(1, minutesAgo: span + 600), sample(2, minutesAgo: span + 300)] + kept
        #expect(QuotaBurn.make(samples: withOld, now: now) == QuotaBurn.make(samples: kept, now: now))
        #expect(QuotaBurn.make(samples: kept, now: now).buckets.compactMap { $0 }.isEmpty == false)
    }
}
