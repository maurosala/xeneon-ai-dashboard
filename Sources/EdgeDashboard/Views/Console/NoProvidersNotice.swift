import SwiftUI

/// Every provider hidden: "Nessun provider selezionato", not an empty list, and "Apri impostazioni" (the same action
/// as the top bar's ⚙).
struct NoProvidersNotice: View {
    let actions: ConsoleActions
    var showsButton = true
    let scale: CGFloat

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.SessionLine.emptyNoteGap * scale) {
            Text(Copy.noProviders)
                .hudMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
                .foregroundStyle(Theme.Palette.textPrimary)
            if showsButton {
                Button(Copy.openSettings) { actions.showSettings { openSettings() } }
                    .buttonStyle(.hud)
            }
        }
    }
}
