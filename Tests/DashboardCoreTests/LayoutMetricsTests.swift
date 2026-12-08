import CoreGraphics
import Testing
@testable import DashboardCore

@Test func edgeSizeIsWideAtScaleOne() {
    let metrics = LayoutMetrics.make(for: CGSize(width: 2560, height: 720))
    #expect(metrics == LayoutMetrics(mode: .wide, scale: 1.0))
}

@Test func halfEdgeIsWideAtMinScaleClamp() {
    let metrics = LayoutMetrics.make(for: CGSize(width: 1280, height: 360))
    #expect(metrics == LayoutMetrics(mode: .wide, scale: 0.6))
}

@Test func squareishWindowIsMedium() {
    #expect(LayoutMetrics.make(for: CGSize(width: 1200, height: 900)).mode == .medium)
}

@Test func mediumStartsExactlyAtMinimumWidth() {
    #expect(LayoutMetrics.make(for: CGSize(width: 900, height: 900)).mode == .medium)
    #expect(LayoutMetrics.make(for: CGSize(width: 899, height: 900)).mode == .narrow)
}

@Test func wideStartsExactlyAtAspectRatioThreshold() {
    #expect(LayoutMetrics.make(for: CGSize(width: 2200, height: 1000)).mode == .wide)
    #expect(LayoutMetrics.make(for: CGSize(width: 2199, height: 1000)).mode == .medium)
}

@Test func smallWindowIsNarrow() {
    #expect(LayoutMetrics.make(for: CGSize(width: 600, height: 900)).mode == .narrow)
}

@Test func hugeWindowClampsScale() {
    let metrics = LayoutMetrics.make(for: CGSize(width: 5120, height: 1440))
    #expect(metrics == LayoutMetrics(mode: .wide, scale: 1.6))
}

@Test func degenerateSizeDoesNotCrash() {
    #expect(LayoutMetrics.make(for: .zero) == LayoutMetrics(mode: .narrow, scale: 0.6))
}

@Test func scaledMultipliesByScale() {
    #expect(LayoutMetrics(mode: .wide, scale: 0.5).scaled(130) == 65)
}

@Test func allRowsShownWhenTheyFit() {
    // 5 × 64 + 4 × 12 = 368
    #expect(SessionListFit.contentHeight(rows: 5, rowHeight: 64, spacing: 12) == 368)
    #expect(SessionListFit.visibleCount(total: 5, availableHeight: 368, rowHeight: 64, spacing: 12, overflowHeight: 30) == 5)
}

@Test func overflowLineReservesSpaceAndNeverHalvesARow() {
    // 3 × (64 + 12) + 30 = 258 ≤ 300; a 4th row would need 334
    #expect(SessionListFit.visibleCount(total: 5, availableHeight: 300, rowHeight: 64, spacing: 12, overflowHeight: 30) == 3)
}

@Test func noRowsWhenSpaceIsTooSmall() {
    #expect(SessionListFit.visibleCount(total: 5, availableHeight: 10, rowHeight: 64, spacing: 12, overflowHeight: 30) == 0)
    #expect(SessionListFit.visibleCount(total: 0, availableHeight: 10, rowHeight: 64, spacing: 12, overflowHeight: 30) == 0)
    #expect(SessionListFit.contentHeight(rows: 0, rowHeight: 64, spacing: 12) == 0)
}

@Test func windowModeRawValuesStable() {
    #expect(WindowMode.edge.rawValue == "edge")
    #expect(WindowMode.window.rawValue == "window")
    #expect(WindowMode.floating.rawValue == "floating")
    #expect(WindowMode(rawValue: "floating") == .floating)
}
