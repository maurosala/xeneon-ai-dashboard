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

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let content = CGSize(width: max(proxy.size.width - 2 * padding, 0), height: max(proxy.size.height - 2 * padding, 0))
            ZStack(alignment: .topLeading) {
                HUDBackground(size: proxy.size, scale: metrics.scale)
                layout(metrics: metrics, size: content)
                    .frame(width: content.width, height: content.height, alignment: .topLeading)
                    .padding(padding)
                footer(metrics: metrics, size: proxy.size, padding: padding)
            }
        }
    }

    @ViewBuilder
    private func layout(metrics: LayoutMetrics, size: CGSize) -> some View {
        switch metrics.mode {
        case .wide: ThreeColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        case .medium: TwoColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        case .narrow: SingleColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        }
    }

    /// Inside the bottom padding: the ticker takes the width the status note leaves.
    private func footer(metrics: LayoutMetrics, size: CGSize, padding: CGFloat) -> some View {
        let scale = metrics.scale
        let hasStatus = isImporting || state.ingestionError != nil
        return HStack(alignment: .bottom, spacing: Theme.Size.columnGap * scale) {
            if metrics.mode != .narrow {
                TelemetryTicker(
                    text: TelemetryLine.text(state: state, anthropicUpdatedAt: anthropicUpdatedAt, now: now),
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
