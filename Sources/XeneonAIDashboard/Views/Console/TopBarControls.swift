import SwiftUI
import DashboardCore

/// STATISTICS (pressed while the detail shows the statistics), ⚙ and the window-mode menu of the top bar, as the
/// mockup's console buttons. The menu holds the same items as the menu bar's "Window" section (`WindowModeItems`).
/// Compact: symbols only.
struct TopBarControls: View {
    let actions: ConsoleActions
    let isCompact: Bool
    var isStatisticsActive = false

    @Environment(\.consoleScale) private var scale
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: Theme.TopBar.buttonGap * scale) {
            Button { actions.showStatistics() } label: {
                ControlLabel(title: Copy.statistics, symbol: Theme.Symbol.statistics, showsTitle: !isCompact)
            }
            .buttonStyle(.console(isActive: isStatisticsActive))
            .accessibilityAddTraits(isStatisticsActive ? .isSelected : [])
            Button { actions.showSettings { openSettings() } } label: {
                ControlSymbol(name: Theme.Symbol.settings)
            }
            .buttonStyle(.consoleSquare)
            .accessibilityLabel(Copy.settingsButton)
            windowMenu
        }
    }

    private var windowMenu: some View {
        let current = actions.windowMode.current
        return Menu {
            WindowModeItems(choice: actions.windowMode)
        } label: {
            ControlLabel(title: Copy.windowMode(current), symbol: Theme.Symbol.windowMode(current), showsTitle: !isCompact)
        }
        .menuStyle(.button)
        .buttonStyle(.console)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Copy.windowSetting)
    }
}

/// Symbol and title of a console button, the title dropped when compact.
private struct ControlLabel: View {
    let title: String
    let symbol: String
    let showsTitle: Bool
    @Environment(\.consoleScale) private var scale

    var body: some View {
        HStack(spacing: Theme.ConsoleButton.iconGap * scale) {
            ControlSymbol(name: symbol)
            if showsTitle { Text(title) }
        }
    }
}

/// A button's SF Symbol at the mockup's icon size.
private struct ControlSymbol: View {
    let name: String
    @Environment(\.consoleScale) private var scale

    var body: some View {
        Image(systemName: name)
            .font(.system(size: Theme.ConsoleButton.iconSize * scale))
    }
}
