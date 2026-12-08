import Foundation
import Testing
@testable import DashboardCore

@Test func phaseZeroIsAtRest() {
    let p = HUDPhase.still
    #expect(p.tickRotationDegrees == 0)
    #expect(p.segmentRotationDegrees == 0)
    #expect(p.pulse == 0)
    #expect(p.sweepFraction == 0)
    #expect(p.gridOffsetFraction == 0)
    #expect(p.scanFraction == 0)
    #expect(p.tickerFraction == 0)
    #expect(p.isAtRest)
    #expect(!HUDPhase(elapsed: 0.9).isAtRest)
}

@Test func rotationsFollowTheirPeriods() {
    #expect(abs(HUDPhase(elapsed: 6).tickRotationDegrees - 90) < 0.001)
    #expect(abs(HUDPhase(elapsed: 10).segmentRotationDegrees + 90) < 0.001)
    #expect(abs(HUDPhase(elapsed: 24).tickRotationDegrees) < 0.001)
}

@Test func sweepIsATriangleWave() {
    #expect(abs(HUDPhase(elapsed: 3.5).sweepFraction - 1) < 0.001)
    #expect(abs(HUDPhase(elapsed: 1.75).sweepFraction - 0.5) < 0.001)
    #expect(abs(HUDPhase(elapsed: 7).sweepFraction) < 0.001)
}

@Test func pulseStaysInUnitRangeAndPeaksMidPeriod() {
    #expect(abs(HUDPhase(elapsed: 0.9).pulse - 1) < 0.001)
    for step in 0..<200 {
        let value = HUDPhase(elapsed: Double(step) * 0.037).pulse
        #expect(value >= 0 && value <= 1)
    }
}

@Test func gridScanTickerWrap() {
    #expect(abs(HUDPhase(elapsed: 15).gridOffsetFraction - 0.5) < 0.001)
    #expect(abs(HUDPhase(elapsed: 30).gridOffsetFraction) < 0.001)
    #expect(abs(HUDPhase(elapsed: 3).scanFraction - 0.5) < 0.001)
    #expect(abs(HUDPhase(elapsed: 6).scanFraction) < 0.001)
    #expect(abs(HUDPhase(elapsed: 10).tickerFraction - 0.25) < 0.001)
    #expect(abs(HUDPhase(elapsed: 40).tickerFraction) < 0.001)
}

@Test func negativeElapsedStaysInRange() {
    #expect(HUDPhase(elapsed: -1).scanFraction >= 0)
    #expect(HUDPhase(elapsed: -1).scanFraction < 1)
}
