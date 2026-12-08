import SwiftUI
import DashboardCore

/// The console's top strip: the Mac's name, "◆ N AL LAVORO" and "◆ N ASPETTANO TE" (amber while someone waits),
/// both from the projected state, a discreet "⚠ CODEX DATI DATATI" when a visible provider's data is degraded
/// (`StaleDataIndicator`), then STATISTICHE, ⚙ and the window-mode menu. When it does not fit, the name goes and the
/// controls and the note keep only their symbols.
struct TopBar: View {
    /// Projected (`VisibleProjection`): counts and the note follow the visible providers.
    let state: DashboardState
    let now: Date
    let macName: String
    let actions: ConsoleActions
    /// The detail shows the statistics: STATISTICHE is lit.
    var isStatisticsActive = false

    @Environment(\.hudScale) private var scale
    @Environment(\.reduceTransparency) private var reduceTransparency
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(alignment: .bottom) { divider }
        .background { if reduceTransparency { Theme.Palette.panelSolid } }
    }

    private func bar(isCompact: Bool) -> some View {
        HStack(spacing: Theme.TopBar.itemGap * scale) {
            if !isCompact {
                Text(macName)
                    .hudDisplay(Theme.FontSize.macName, tracking: Theme.Tracking.macName, scale: scale)
                    .textCase(.uppercase)
                    .foregroundStyle(increaseContrast ? Theme.Palette.textPrimary : Theme.Palette.ice)
                    .shadow(color: Theme.Palette.labelGlow, radius: Theme.TopBar.nameGlow * scale)
            }
            count(Copy.workingCount(state.workingCount), color: Theme.Palette.working)
            count(Copy.waitingCount(state.waitingCount), color: state.waitingCount > 0
                  ? Theme.Palette.waiting : Theme.Palette.secondaryText(highContrast: increaseContrast))
            Spacer(minLength: 0)
            if let stale = StaleDataIndicator.providers(in: state, now: now) {
                StaleDataNote(providers: stale, showsText: !isCompact, scale: scale)
            }
            TopBarControls(actions: actions, isCompact: isCompact, isStatisticsActive: isStatisticsActive)
        }
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func count(_ text: String, color: Color) -> some View {
        Text("\(Copy.countMarker) \(text)")
            .hudMono(Theme.FontSize.topBarCount, tracking: Theme.Tracking.topBarCount, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .shadow(color: color.opacity(Theme.Opacity.labelGlow), radius: Theme.TopBar.countGlow * scale)
            .fixedSize()
    }

    private var divider: some View {
        Rectangle()
            .fill(LinearGradient(
                colors: [Theme.Palette.cyan.opacity(increaseContrast ? 1 : Theme.TopBar.dividerOpacity), .clear],
                startPoint: .leading, endPoint: .trailing
            ))
            .frame(height: Theme.TopBar.dividerHeight * scale)
    }
}

/// "⚠ CLAUDE · CODEX DATI DATATI": cool and discreet (details stay in the diagnostics); symbol only when compact.
private struct StaleDataNote: View {
    let providers: [Provider]
    let showsText: Bool
    let scale: CGFloat

    var body: some View {
        let text = Copy.staleProviders(providers)
        HStack(spacing: Theme.TopBar.symbolGap * scale) {
            Image(systemName: Theme.Symbol.warning)
            if showsText { Text(text) }
        }
        .hudMono(Theme.FontSize.staleNote, tracking: Theme.Tracking.staleNote, scale: scale)
        .textCase(.uppercase)
        .foregroundStyle(Theme.Palette.staleNote)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
