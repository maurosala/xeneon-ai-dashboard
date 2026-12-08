import SwiftUI
import DashboardCore

/// The whole dashboard: the HUD background, the top bar, the layout picked from the available size (spec §5) and,
/// along the bottom, the telemetry ticker (not in the narrow layout) and the status note. Presentation only;
/// animated parts read `\.hudPhase`.
struct DashboardView: View {
    /// Already projected on `preferences.visibleProviders` (`VisibleProjection`).
    let state: DashboardState
    /// Providers shown (the ticker names only these) and the window each quota card shows.
    let preferences: ConsolePreferences
    let now: Date
    let macName: String
    var actions = ConsoleActions.inert
    /// Last read of the Anthropic limits, for the ticker; `nil` leaves its segment out.
    var anthropicUpdatedAt: Date?
    var isImporting = false
    /// Opacity of the HUD base fill (below 1 with the translucent background); grid, scan and content stay full.
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let width = max(proxy.size.width - 2 * padding, 0)
            let barHeight = metrics.scaled(Theme.TopBar.height + Theme.TopBar.gap)
            let zones = CGSize(width: width, height: max(proxy.size.height - 2 * padding - barHeight, 0))
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: metrics.scaled(Theme.TopBar.gap)) {
                    TopBar(state: state, now: now, macName: macName, actions: actions)
                        .frame(height: metrics.scaled(Theme.TopBar.height))
                    layout(metrics: metrics, size: zones)
                        .frame(width: zones.width, height: zones.height, alignment: .topLeading)
                }
                .environment(\.hudScale, metrics.scale)
                .padding(padding)
                footer(metrics: metrics, size: proxy.size, padding: padding)
            }
        }
        .background { background }
    }

    /// Also under the titlebar of the window mode, which the layout keeps out of.
    private var background: some View {
        GeometryReader { proxy in
            HUDBackground(
                size: proxy.size, scale: LayoutMetrics.make(for: proxy.size).scale, baseFillOpacity: baseFillOpacity
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func layout(metrics: LayoutMetrics, size: CGSize) -> some View {
        let quotas = QuotaZoneInput(
            state: state, preferences: preferences, now: now, onSelectLimit: actions.selectLimit
        )
        switch metrics.mode {
        case .wide: ThreeColumnLayout(state: state, quotas: quotas, now: now, size: size, scale: metrics.scale)
        case .medium: TwoColumnLayout(state: state, quotas: quotas, now: now, size: size, scale: metrics.scale)
        case .narrow: SingleColumnLayout(state: state, quotas: quotas, now: now, size: size, scale: metrics.scale)
        }
    }

    /// Inside the bottom padding: the ticker takes the width the status note leaves.
    private func footer(metrics: LayoutMetrics, size: CGSize, padding: CGFloat) -> some View {
        let scale = metrics.scale
        let hasStatus = isImporting || state.ingestionError != nil
        return HStack(alignment: .bottom, spacing: Theme.Size.columnGap * scale) {
            if metrics.mode != .narrow {
                TelemetryTicker(
                    text: TelemetryLine.text(
                        state: state,
                        visible: preferences.visibleProviders, anthropicUpdatedAt: anthropicUpdatedAt, now: now
                    ),
                    scale: scale
                )
            }
            if hasStatus {
                StatusNote(isImporting: isImporting, error: state.ingestionError, scale: scale)
                    .frame(maxWidth: size.width * Theme.Proportion.statusNoteMaxWidth, alignment: .trailing)
            }
        }
        .padding(.horizontal, padding)
        .padding(.bottom, Theme.Size.footerInset * scale)
        .frame(width: size.width, height: size.height, alignment: .bottomTrailing)
    }
}
