import CoreGraphics

/// How the quota cards fill their column in the wide and medium layouts (design "Altezza"). The cards share the
/// height the column would have if the window's content were `max(720, 720·scale)` high: at 720 they reach the
/// bottom, in a taller window they keep that size with free space below. Pure arithmetic on heights already scaled
/// to the layout; the App's column layout measures the cards and places them.
public enum QuotaColumnFit {
    /// The column's height the cards share: `column` less what the window has above the reference height
    /// `max(720, 720·scale)`, never below 0.
    public static func lockedHeight(column: CGFloat, window: CGFloat, scale: CGFloat) -> CGFloat {
        let reference = max(AppConstants.layoutReferenceHeight, AppConstants.layoutReferenceHeight * scale)
        return max(column - max(0, window - reference), 0)
    }

    /// Each card's height: its minimum plus an equal share of what `available` leaves after the minimums and the
    /// gaps between the cards. With nothing left over, the minimums unchanged (the zone scrolls).
    public static func cardHeights(minimums: [CGFloat], available: CGFloat, spacing: CGFloat) -> [CGFloat] {
        guard !minimums.isEmpty else { return [] }
        let gaps = spacing * CGFloat(minimums.count - 1)
        let leftover = available - minimums.reduce(0, +) - gaps
        guard leftover > 0 else { return minimums }
        let share = leftover / CGFloat(minimums.count)
        return minimums.map { $0 + share }
    }
}
