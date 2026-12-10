import SwiftUI

/// Every provider hidden: "No provider selected", not an empty list, and "Open Settings" (the same action
/// as the top bar's ⚙).
struct NoProvidersNotice: View {
    let actions: ConsoleActions
    var showsButton = true
    let scale: CGFloat

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.SessionLine.emptyNoteGap * scale) {
            Text(Copy.noProviders)
                .consoleMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
                .foregroundStyle(Theme.Palette.textPrimary)
            if showsButton {
                Button(Copy.openSettings) { actions.showSettings { openSettings() } }
                    .buttonStyle(.console)
            }
        }
    }
}
