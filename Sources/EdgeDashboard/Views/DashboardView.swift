import SwiftUI
import DashboardCore

/// The whole dashboard: the HUD background, the layout picked from the available size (spec §5) and, along the
/// bottom, the telemetry ticker (not in the narrow layout) and the status note. Presentation only; animated parts
/// read `\.hudPhase`.
struct DashboardView: View {
    let state: DashboardState
    let now: Date
    /// Last read of the Anthropic limits, for the ticker; `nil` leaves its segment out.
    var anthropicUpdatedAt: Date?
    var isImporting = false
    /// Providers shown; Task 5 reads it from the saved console preferences.
    private let visibleProviders = ConsolePreferences().visibleProviders
    /// Opacity of the HUD base fill (below 1 with the translucent background); grid, scan and content stay full.
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity

    /// What the console shows: only the visible providers.
    private var shown: DashboardState { VisibleProjection.project(state, visible: visibleProviders) }

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let content = CGSize(width: max(proxy.size.width - 2 * padding, 0), height: max(proxy.size.height - 2 * padding, 0))
            ZStack(alignment: .topLeading) {
                layout(metrics: metrics, size: content)
                    .frame(width: content.width, height: content.height, alignment: .topLeading)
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
        switch metrics.mode {
        case .wide: ThreeColumnLayout(state: shown, now: now, size: size, scale: metrics.scale)
        case .medium: TwoColumnLayout(state: shown, now: now, size: size, scale: metrics.scale)
        case .narrow: SingleColumnLayout(state: shown, now: now, size: size, scale: metrics.scale)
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
                        state: shown,
                        visible: visibleProviders, anthropicUpdatedAt: anthropicUpdatedAt, now: now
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
