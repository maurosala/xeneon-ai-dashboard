import Foundation
import Testing
@testable import DashboardCore

@Test func phaseZeroIsAtRest() {
    let p = HUDPhase.still
    #expect(p.tickRotationDegrees == 0)
    #expect(p.segmentRotationDegrees == 0)
    #expect(p.pulse == 0)
    #expect(p.tickerFraction == 0)
}

@Test func rotationsFollowTheirPeriods() {
    #expect(abs(HUDPhase(elapsed: 6).tickRotationDegrees - 90) < 0.001)
    #expect(abs(HUDPhase(elapsed: 10).segmentRotationDegrees + 90) < 0.001)
    #expect(abs(HUDPhase(elapsed: 24).tickRotationDegrees) < 0.001)
}

@Test func pulseStaysInUnitRangeAndPeaksMidPeriod() {
    #expect(abs(HUDPhase(elapsed: 0.9).pulse - 1) < 0.001)
    for step in 0..<200 {
        let value = HUDPhase(elapsed: Double(step) * 0.037).pulse
        #expect(value >= 0 && value <= 1)
    }
}

@Test func tickerWraps() {
    #expect(abs(HUDPhase(elapsed: 10).tickerFraction - 0.25) < 0.001)
    #expect(abs(HUDPhase(elapsed: 40).tickerFraction) < 0.001)
}

@Test func negativeElapsedStaysInRange() {
    #expect(HUDPhase(elapsed: -1).tickerFraction >= 0)
    #expect(HUDPhase(elapsed: -1).tickerFraction < 1)
}

@Test func motionCountsFromItsStartWhileAnimating() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let motion = HUDMotion(isAnimating: true, startedAt: start)
    #expect(motion.phase(at: start) == .still)
    #expect(motion.phase(at: start.addingTimeInterval(6)) == HUDPhase(elapsed: 6))
}

@Test func pausedMotionShowsItsRestingPhaseWhateverTheDate() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(HUDMotion(isAnimating: false, startedAt: start).phase(at: start.addingTimeInterval(6)) == .still)
    let peak = HUDPhase(elapsed: HUDTiming.pulsePeriod / 2)
    let snapshot = HUDMotion(restingPhase: peak)
    #expect(snapshot.phase(at: Date()) == peak)
    #expect(abs(snapshot.phase(at: .distantFuture).pulse - 1) < 0.001)
}
