import SwiftUI
import DashboardCore

/// The quota cards of the wide and medium layouts, top-aligned in the height they share (`QuotaColumnFit`): the
/// column's height as it would be with a window `max(720, 720·scale)` high, so at 720 the cards reach the bottom and
/// in a taller window they keep that size with free space below. Each card gets its minimum (measured at the
/// column's width and no height), then an equal share of what is left. Ideally (no height proposed) it is as tall
/// as the minimums, so `QuotaZone` can fall back to scrolling when they do not fit. Synchronous, so the
/// `--render-preview` snapshots lay it out like the window does.
struct QuotaColumnLayout: Layout {
    /// The window's content height (`\.windowContentHeight`).
    let windowHeight: CGFloat
    let scale: CGFloat
    /// Between the cards, after the layout scale.
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let minimums = minimums(of: subviews, width: width)
        let natural = minimums.reduce(0, +) + spacing * CGFloat(max(minimums.count - 1, 0))
        return CGSize(width: width, height: max(proposal.height ?? natural, natural))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let locked = QuotaColumnFit.lockedHeight(column: bounds.height, window: windowHeight, scale: scale)
        let heights = QuotaColumnFit.cardHeights(
            minimums: minimums(of: subviews, width: bounds.width), available: locked, spacing: spacing
        )
        var y = bounds.minY
        for (card, height) in zip(subviews, heights) {
            card.place(
                at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
            y += height + spacing
        }
    }

    private func minimums(of subviews: Subviews, width: CGFloat) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: 0)).height }
    }
}

extension EnvironmentValues {
    /// The height of the window's content, for the quota cards' shared height (`QuotaColumnLayout`). Set by
    /// `DashboardView` from the size it lays out in; the reference height until then.
    @Entry var windowContentHeight: CGFloat = AppConstants.layoutReferenceHeight
}
