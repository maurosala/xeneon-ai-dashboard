import Foundation
import Testing
@testable import DashboardCore

struct LimitsMergerTests {
    private let early = Date(timeIntervalSince1970: 1_796_700_000)
    private let late = Date(timeIntervalSince1970: 1_796_710_000)
    private let reset = Date(timeIntervalSince1970: 1_796_720_000)

    private func window(_ percent: Double) -> LimitWindow {
        LimitWindow(usedPercent: percent, windowMinutes: 300, resetsAt: reset)
    }

    private func limits(five: Double?, weekly: Double?, at date: Date) -> ProviderLimits {
        ProviderLimits(provider: .claude, fiveHour: five.map(window), weekly: weekly.map(window), observedAt: date)
    }

    @Test func noStoredGivesIncoming() {
        let incoming = limits(five: 1, weekly: nil, at: late)
        #expect(LimitsMerger.merge(incoming, into: nil) == incoming)
    }

    @Test func newerIncomingReplacesBothWindows() {
        let merged = LimitsMerger.merge(limits(five: 18, weekly: 32, at: late), into: limits(five: 50, weekly: 60, at: early))
        #expect(merged == limits(five: 18, weekly: 32, at: late))
    }

    @Test func incomingMissingWindowKeepsStored() {
        let merged = LimitsMerger.merge(limits(five: 18, weekly: nil, at: late), into: limits(five: 50, weekly: 60, at: early))
        #expect(merged == limits(five: 18, weekly: 60, at: late))
    }

    @Test func olderIncomingDoesNotOverwrite() {
        let stored = limits(five: 18, weekly: 32, at: late)
        #expect(LimitsMerger.merge(limits(five: 50, weekly: 60, at: early), into: stored) == stored)
    }

    @Test func olderIncomingFillsAWindowTheStoredLacks() {
        let merged = LimitsMerger.merge(limits(five: 50, weekly: 60, at: early), into: limits(five: 18, weekly: nil, at: late))
        #expect(merged == limits(five: 18, weekly: 60, at: late))
    }

    @Test func equalObservedAtPrefersIncoming() {
        let merged = LimitsMerger.merge(limits(five: 5, weekly: nil, at: late), into: limits(five: 9, weekly: 9, at: late))
        #expect(merged == limits(five: 5, weekly: 9, at: late))
    }
}
