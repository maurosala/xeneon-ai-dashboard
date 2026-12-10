import SwiftUI
import DashboardCore

/// The model groups after the primary one (Antigravity), one compact row each, at most `Theme.Quota.maxGroupRows`:
/// "CLAUDE AND GPT MODELS   7D ▮▮▮▮▯▯ 100%". Each row shows the card's selected window when the group has a
/// reading there, otherwise the one it has (`QuotaWindowChoice`), labelled.
struct QuotaGroupRows: View {
    let groups: [QuotaGroupDisplay]
    let selected: LimitWindowKind
    let color: Color
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Quota.groupRowGap * scale) {
            ForEach(Array(groups.prefix(Theme.Quota.maxGroupRows).enumerated()), id: \.offset) { _, group in
                QuotaGroupRow(
                    group: group, kind: QuotaWindowChoice.shown(selected: selected, group: group),
                    color: color, scale: scale
                )
            }
        }
    }
}

/// One group: its name in mono (truncated when long), then its window, a bar filled with the remaining share and the
/// value; a window that has not started shows "not yet used" in place of the bar.
private struct QuotaGroupRow: View {
    let group: QuotaGroupDisplay
    let kind: LimitWindowKind
    let color: Color
    let scale: CGFloat

    var body: some View {
        let window = group.window(kind)
        HStack(spacing: Theme.Quota.secondaryItemGap * scale) {
            Text(group.name)
                .truncationMode(.tail)
                .frame(minWidth: Theme.Quota.groupNameMinWidth * scale, maxWidth: .infinity, alignment: .leading)
            Text(Copy.windowLabel(kind))
            if let note = QuotaText.groupNote(window) {
                // A window not yet used: the note says more than a full bar, in its place.
                Text(note)
                    .layoutPriority(1)
            } else {
                SegmentedBar(
                    fraction: window.remainingFraction, color: color, width: Theme.Quota.groupBarWidth * scale,
                    scale: scale
                )
            }
            Text(QuotaText.value(window))
                .frame(minWidth: Theme.Quota.groupValueMinWidth * scale, alignment: .trailing)
                // The name truncates first, down to its minimum: the value is what the row is for.
                .layoutPriority(1)
        }
        .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
        .textCase(.uppercase)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
