import SwiftUI
import DashboardCore

/// "CPU 23%  ·  MEM 41%" before STATISTICS: the Mac's processor busy share and memory pressure, each amber or red
/// when loaded (`LoadLevel`). Reads `SystemLoadMonitor` itself, so a new reading redraws this view alone. Nothing
/// until a reading exists.
struct SystemLoadReadout: View {
    @Environment(\.systemLoadMonitor) private var monitor
    @Environment(\.consoleScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        if let load = monitor?.load {
            HStack(spacing: Theme.TopBar.loadItemGap * scale) {
                item(Copy.cpuLoad(load.cpuPercent), level: load.cpuLevel)
                Text(Copy.loadSeparator).foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                item(Copy.memoryLoad(load.memory.percent), level: load.memory.level)
            }
            .consoleMono(Theme.Component.pillFont, tracking: Theme.Component.pillTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private func item(_ text: String, level: LoadLevel) -> some View {
        Text(text).foregroundStyle(color(level))
    }

    private func color(_ level: LoadLevel) -> Color {
        switch level {
        case .normal: Theme.Palette.secondaryText(highContrast: increaseContrast)
        case .warning: Theme.Palette.waiting
        case .critical: Theme.Palette.error
        }
    }
}
