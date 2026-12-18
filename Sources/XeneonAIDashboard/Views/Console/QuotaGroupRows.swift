import SwiftUI
import DashboardCore

/// The model groups after the primary one (Antigravity), one compact row each, at most `Theme.Quota.maxGroupRows`:
/// "7D ▮▮▮▮▯▯ 66%   CLAUDE AND GPT MODELS", as the row above them. Each row shows the card's selected window when the
/// group has a reading there, otherwise the one it has (`QuotaWindowChoice`), labelled. A window that has not started
/// is a full bar and "100%", so every row keeps the same shape.
struct QuotaGroupRows: View {
    let groups: [QuotaGroupDisplay]
    let selected: LimitWindowKind
    let color: Color
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Quota.groupRowGap * scale) {
            ForEach(Array(groups.prefix(Theme.Quota.maxGroupRows).enumerated()), id: \.offset) { _, group in
                let kind = QuotaWindowChoice.shown(selected: selected, group: group)
                let window = group.window(kind)
                QuotaSecondaryRow(
                    kind: kind, window: window, fraction: window.remainingFraction, note: group.name,
                    color: color, scale: scale
                )
            }
        }
    }
}
