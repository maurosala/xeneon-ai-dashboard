import SwiftUI
import DashboardCore

/// ⇄ at the right end of the ACCOUNT QUOTA heading: every card shows the other window in its ring (saved in
/// `ConsolePreferences.selectedLimit`). Drawn like the heading; the tap area reaches past the symbol
/// (`Theme.Quota.swapTouchInset`) without changing the layout.
struct QuotaSwapButton: View {
    /// The window it shows, read as its label ("7d").
    let kind: LimitWindowKind
    let scale: CGFloat
    let action: () -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Button(action: action) {
            Image(systemName: Theme.Symbol.swapWindow)
                .font(.consoleMono(size: Theme.Component.sectionFont, scale: scale, weight: .bold))
                .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                .padding(Theme.Quota.swapTouchInset * scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-Theme.Quota.swapTouchInset * scale)
        .accessibilityLabel(Copy.windowLabel(kind))
        .accessibilityHint(Copy.switchWindowHint)
    }
}
