import SwiftUI
import DashboardCore

/// One line of mono telemetry (`TelemetryLine`) scrolling left, one copy of the text per `HUDTiming.tickerPeriod`,
/// clipped to its width, on its own clock. Shown in the wide and medium layouts only.
struct TelemetryTicker: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        let copies = CGFloat(Theme.Size.tickerCopies)
        let strip = TickerStrip(text: text, scale: scale)
        // An overlay, so the strip's natural width never widens the ticker itself.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.tickerHeight * scale)
            .overlay(alignment: .leading) {
                HUDClock { phase in
                    let fraction = CGFloat(phase.tickerFraction)
                    // Moves by whole copies of the text, so the end of a cycle looks exactly like its start.
                    strip.visualEffect { content, proxy in
                        content.offset(x: -fraction * proxy.size.width / copies)
                    }
                }
            }
            .clipped()
    }
}

/// `Theme.Size.tickerCopies` copies of the text end to end, at their natural width. Built outside the clock, so the
/// repeated string is made only when the text or the scale change, not every frame.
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
