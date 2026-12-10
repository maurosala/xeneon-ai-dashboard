import CoreGraphics
import Testing
@testable import DashboardCore

@Suite struct QuotaColumnFitTests {
    /// On the Edge (720 high at scale 1) the cards take the whole column.
    @Test func edgeHeightKeepsColumn() {
        #expect(QuotaColumnFit.lockedHeight(column: 600, window: 720, scale: 1) == 600)
    }

    /// A taller window at the same scale: the cards keep the height they have at 720, the rest stays free.
    @Test func tallerWindowKeepsCardsAt720() {
        #expect(QuotaColumnFit.lockedHeight(column: 880, window: 1000, scale: 1) == 600)
    }

    /// The first-launch window (720 high, scale clamped to 0.6): the cards fill the column.
    @Test func smallScaleWindowFillsAt720() {
        #expect(QuotaColumnFit.lockedHeight(column: 640, window: 720, scale: 0.6) == 640)
    }

    /// A window larger in both dimensions: the reference height grows with the scale, and the cards with it.
    @Test func scaledUpWindowGrows() {
        // Typed: inside `#expect` an untyped integer expression stays `Int` and never equals the `CGFloat`.
        let expected: CGFloat = 1300 - (1440 - 1152)
        #expect(QuotaColumnFit.lockedHeight(column: 1300, window: 1440, scale: 1.6) == expected)
    }

    /// Never below zero, however short the column.
    @Test func lockedHeightNeverNegative() {
        #expect(QuotaColumnFit.lockedHeight(column: 100, window: 1000, scale: 1) == 0)
    }

    /// What is left after the minimums and the gaps goes to every card in equal parts.
    @Test func leftoverSharedEqually() {
        #expect(QuotaColumnFit.cardHeights(minimums: [100, 100, 130], available: 400, spacing: 5) == [120, 120, 150])
    }

    /// Fewer cards share the same height.
    @Test func twoCardsShareLockedHeight() {
        #expect(QuotaColumnFit.cardHeights(minimums: [100, 120], available: 400, spacing: 10) == [185, 205])
    }

    /// No leftover: the minimums stay, and the zone scrolls.
    @Test func overflowKeepsMinimums() {
        #expect(QuotaColumnFit.cardHeights(minimums: [200, 200, 200], available: 400, spacing: 10) == [200, 200, 200])
    }

    /// No card, nothing to share.
    @Test func noCardsNoHeights() {
        #expect(QuotaColumnFit.cardHeights(minimums: [], available: 400, spacing: 10).isEmpty)
    }
}
