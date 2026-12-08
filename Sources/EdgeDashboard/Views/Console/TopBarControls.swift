import SwiftUI
import DashboardCore

/// STATISTICHE (lit while the detail shows the statistics), ⚙ and the window-mode menu of the top bar. The menu holds the same items as the menu bar's
/// "Finestra" section (`WindowModeItems`). Compact: symbols only.
struct TopBarControls: View {
    let actions: ConsoleActions
    let isCompact: Bool
    var isStatisticsActive = false

    @Environment(\.hudScale) private var scale
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: Theme.TopBar.buttonGap * scale) {
            Button { actions.showStatistics() } label: {
                HUDLabel(title: Copy.statistics, symbol: Theme.Symbol.statistics, showsTitle: !isCompact)
            }
            .buttonStyle(.hud(isActive: isStatisticsActive))
            .accessibilityAddTraits(isStatisticsActive ? .isSelected : [])
            Button { actions.showSettings { openSettings() } } label: {
                Image(systemName: Theme.Symbol.settings)
            }
            .accessibilityLabel(Copy.settingsButton)
            windowMenu
        }
        .buttonStyle(.hud)
    }

    private var windowMenu: some View {
        let current = actions.windowMode.current
        return Menu {
            WindowModeItems(choice: actions.windowMode)
        } label: {
            HUDLabel(title: Copy.windowMode(current), symbol: Theme.Symbol.windowMode(current), showsTitle: !isCompact)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Copy.windowSetting)
    }
}

/// Symbol and title of a HUD control, the title dropped when compact.
private struct HUDLabel: View {
    let title: String
    let symbol: String
    let showsTitle: Bool
    @Environment(\.hudScale) private var scale

    var body: some View {
        HStack(spacing: Theme.HUDButton.iconGap * scale) {
            Image(systemName: symbol)
            if showsTitle { Text(title) }
        }
    }
}
