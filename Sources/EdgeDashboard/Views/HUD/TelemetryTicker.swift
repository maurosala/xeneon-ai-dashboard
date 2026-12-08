import SwiftUI
import DashboardCore

/// One line of mono telemetry (`TelemetryLine`) scrolling left, one copy of the text per `HUDTiming.tickerPeriod`,
/// clipped to its width; Core Animation moves it (`MotionLayer`, `LayerMotion.scroll`). Shown in the wide and medium
/// layouts only.
struct TelemetryTicker: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        // An overlay, so the strip's natural width never widens the ticker itself. It moves by whole copies of the
        // text, so the end of a cycle looks exactly like its start.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.tickerHeight * scale)
            .overlay(alignment: .leading) {
                MotionLayer(
                    motion: .scroll(copies: Theme.Size.tickerCopies), sizing: .natural,
                    key: TickerKey(text: text, scale: scale)
                ) {
                    TickerStrip(text: text, scale: scale)
                }
            }
            .clipped()
    }
}

/// `Theme.Size.tickerCopies` copies of the text end to end, at their natural width.
private struct TickerStrip: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        Text(String(repeating: text + TelemetryCopy.separator, count: Theme.Size.tickerCopies))
            .font(.hudMono(size: Theme.FontSize.ticker, scale: scale))
            .tracking(Theme.tracking(Theme.Tracking.ticker, size: Theme.FontSize.ticker, scale: scale))
            .foregroundStyle(Theme.Palette.ticker)
            .lineLimit(1)
            .fixedSize()
    }
}

/// What the ticker strip shows: its layer is redrawn only when this changes.
private struct TickerKey: Hashable {
    let text: String
    let scale: CGFloat
}
