import SwiftUI
import DashboardCore

/// The event log along the bottom (`ActivityLine.ticker`: newest first), one line of mono text clipped to its width.
/// Live, it scrolls left one copy of the text per `HUDTiming.tickerPeriod`, Core Animation moving it (`MotionLayer`,
/// `LayerMotion.scroll`) and repeating a single rendered copy across the width. With "Still" or "Riduci movimento"
/// (`\.stopsMotion`) it stands still: the line from its start, the newest events, cut at the tail where it no longer
/// fits, updated in place. Shown in the wide and medium layouts only.
struct TelemetryTicker: View {
    let text: String
    let scale: CGFloat

    @Environment(\.stopsMotion) private var stopsMotion

    var body: some View {
        // An overlay, so the line's natural width never widens the ticker itself. It moves by one whole copy of the
        // text per cycle, so the end of a cycle looks exactly like its start.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.tickerHeight * scale)
            .overlay(alignment: .leading) {
                if stopsMotion {
                    TickerText(text: text, scale: scale)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    MotionLayer(
                        motion: .scroll, sizing: .natural, key: TickerKey(text: text, scale: scale)
                    ) {
                        TickerText(text: text + TelemetryCopy.separator, scale: scale)
                            .fixedSize()
                    }
                }
            }
            .clipped()
    }
}

/// The line in the ticker's type: one copy with its separator when it scrolls, the line alone when it stands still.
private struct TickerText: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        Text(text)
            .font(.hudMono(size: Theme.FontSize.ticker, scale: scale))
            .tracking(Theme.tracking(Theme.Tracking.ticker, size: Theme.FontSize.ticker, scale: scale))
            .foregroundStyle(Theme.Palette.ticker)
            .lineLimit(1)
    }
}

/// What the ticker strip shows: its layer is redrawn only when this changes.
private struct TickerKey: Hashable {
    let text: String
    let scale: CGFloat
}
