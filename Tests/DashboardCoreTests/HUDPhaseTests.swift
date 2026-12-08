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

@Test func motionElapsedNeverRunsBackwards() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let motion = HUDMotion(isAnimating: true, startedAt: start)
    #expect(motion.elapsed(at: start.addingTimeInterval(2.5)) == 2.5)
    #expect(motion.elapsed(at: start.addingTimeInterval(-1)) == 0)
}

@Test func cyclesStartAtRestAndEndOneWholeTurnOrCopyLater() {
    #expect(HUDCycle.tickRotation.keyframes == [0, 360])
    #expect(HUDCycle.segmentRotation.keyframes == [0, -360])
    #expect(HUDCycle.ticker.keyframes == [0, 1])
    for cycle in HUDCycle.allCases {
        #expect(cycle.keyframes.first == cycle.value(at: .still))
        #expect(cycle.keyframes.count == cycle.keyframeCount + 1)
    }
}

@Test func pulseKeyframesFollowThePhaseAndLoop() {
    let frames = HUDCycle.pulse.keyframes
    #expect(frames.count == HUDTiming.pulseKeyframeCount + 1)
    #expect(abs(frames[HUDTiming.pulseKeyframeCount / 2] - 1) < 0.001)
    #expect(abs(frames.last! - frames.first!) < 0.001)
    for (step, value) in frames.enumerated() {
        let elapsed = HUDTiming.pulsePeriod * Double(step) / Double(HUDTiming.pulseKeyframeCount)
        #expect(abs(value - HUDPhase(elapsed: elapsed).pulse) < 0.000_001)
    }
}

@Test func cycleValueAtAPhaseMatchesHUDPhase() {
    let phase = HUDPhase(elapsed: 6)
    #expect(HUDCycle.tickRotation.value(at: phase) == phase.tickRotationDegrees)
    #expect(HUDCycle.segmentRotation.value(at: phase) == phase.segmentRotationDegrees)
    #expect(HUDCycle.pulse.value(at: phase) == phase.pulse)
    #expect(HUDCycle.ticker.value(at: phase) == phase.tickerFraction)
}
