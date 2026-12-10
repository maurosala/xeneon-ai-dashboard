import SwiftUI
import DashboardCore

/// One line of mono text (`ActivityLine.ticker`) scrolling left, one copy of the text per `HUDTiming.tickerPeriod`,
/// clipped to its width; Core Animation moves it (`MotionLayer`, `LayerMotion.scroll`), repeating a single rendered
/// copy across the width. Shown in the wide and medium layouts only.
struct TelemetryTicker: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        // An overlay, so the line's natural width never widens the ticker itself. It moves by one whole copy of the
        // text per cycle, so the end of a cycle looks exactly like its start.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.tickerHeight * scale)
            .overlay(alignment: .leading) {
                MotionLayer(
                    motion: .scroll, sizing: .natural, key: TickerKey(text: text, scale: scale)
                ) {
                    TickerCopy(text: text, scale: scale)
                }
            }
            .clipped()
    }
}

/// One copy of the line and its separator, at its natural width.
private struct TickerCopy: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        Text(text + TelemetryCopy.separator)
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
