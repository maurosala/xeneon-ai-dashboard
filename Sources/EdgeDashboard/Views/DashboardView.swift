import SwiftUI
import DashboardCore

/// The whole dashboard: picks the layout from the available size (spec §5). Presentation only.
struct DashboardView: View {
    let state: DashboardState
    let now: Date

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let content = CGSize(width: max(proxy.size.width - 2 * padding, 0), height: max(proxy.size.height - 2 * padding, 0))
            layout(metrics: metrics, size: content)
                .frame(width: content.width, height: content.height, alignment: .topLeading)
                .padding(padding)
        }
        .background(Theme.Palette.background)
    }

    @ViewBuilder
    private func layout(metrics: LayoutMetrics, size: CGSize) -> some View {
        switch metrics.mode {
        case .wide: ThreeColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        case .medium: TwoColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        case .narrow: SingleColumnLayout(state: state, now: now, size: size, scale: metrics.scale)
        }
    }
}
