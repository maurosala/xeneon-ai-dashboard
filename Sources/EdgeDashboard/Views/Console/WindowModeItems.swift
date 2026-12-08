import SwiftUI
import DashboardCore

/// Edge / Standard / Flottante as checkable menu items: the menu bar's "Finestra" section and the top bar's window
/// menu share them, with the same copy and actions. Edge is disabled without its screen.
struct WindowModeItems: View {
    let choice: WindowModeChoice

    var body: some View {
        ForEach(WindowMode.allCases, id: \.self) { mode in
            Toggle(Copy.windowMode(mode), isOn: Binding(
                get: { choice.current == mode },
                // Choosing the checked item again keeps it.
                set: { isOn in if isOn { choice.select(mode) } }
            ))
            .disabled(!choice.isSelectable(mode))
        }
    }
}
