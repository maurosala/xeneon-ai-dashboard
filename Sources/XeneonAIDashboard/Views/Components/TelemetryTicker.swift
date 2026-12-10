import SwiftUI
import DashboardCore

/// The event log along the bottom (`ActivityLine.tickerItems`: newest first), one line of mono text clipped to its
/// width: each item "14:05 // CLAUDE NEEDS YOU", the time and the separators in secondary text, the provider and the
/// word in the colour of the state entered. Live, it scrolls left one copy of the line per `HUDTiming.tickerPeriod`,
/// Core Animation moving it (`MotionLayer`, `LayerMotion.scroll`) and repeating a single rendered copy across the
/// width. With "Still" or "Riduci movimento" (`\.stopsMotion`) it stands still: the line from its start, the newest
/// events, cut at the tail where it no longer fits, updated in place. VoiceOver reads `text`. Shown in the wide and
/// medium layouts only.
struct TelemetryTicker: View {
    let items: [TickerItem]
    /// The same line as plain text (`ActivityLine.ticker`): what VoiceOver reads, and the layer's key.
    let text: String
    let scale: CGFloat

    @Environment(\.stopsMotion) private var stopsMotion
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        // An overlay, so the line's natural width never widens the ticker itself. It moves by one whole copy of the
        // text per cycle, so the end of a cycle looks exactly like its start.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.tickerHeight * scale)
            .overlay(alignment: .leading) {
                if stopsMotion {
                    TickerText(line: line(trailingSeparator: false), scale: scale)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    MotionLayer(
                        motion: .scroll, sizing: .natural,
                        key: TickerKey(text: text, scale: scale, highContrast: increaseContrast)
                    ) {
                        TickerText(line: line(trailingSeparator: true), scale: scale)
                            .fixedSize()
                    }
                }
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    /// One copy of the line, with a separator after the last item when it scrolls, so copies join like the items.
    private func line(trailingSeparator: Bool) -> AttributedString {
        TickerLine.attributed(
            items, secondary: Theme.Palette.secondaryText(highContrast: increaseContrast),
            trailingSeparator: trailingSeparator
        )
    }
}

/// The ticker's items as one coloured line.
enum TickerLine {
    static func attributed(_ items: [TickerItem], secondary: Color, trailingSeparator: Bool) -> AttributedString {
        var line = AttributedString()
        for (index, item) in items.enumerated() {
            if index > 0 { line += run(TelemetryCopy.separator, secondary) }
            if let time = item.time { line += run(time + TelemetryCopy.separator, secondary) }
            line += run(item.label, color(item.tone, secondary: secondary))
        }
        if trailingSeparator { line += run(TelemetryCopy.separator, secondary) }
        return line
    }

    static func color(_ tone: TickerTone, secondary: Color) -> Color {
        switch tone {
        case .working: Theme.Palette.working
        case .needsYou: Theme.Palette.waiting
        case .ready: Theme.Palette.ready
        case .error: Theme.Palette.error
        case .quiet: secondary
        }
    }

    private static func run(_ text: String, _ color: Color) -> AttributedString {
        var run = AttributedString(text)
        run.foregroundColor = color
        return run
    }
}

/// The line in the ticker's type.
private struct TickerText: View {
    let line: AttributedString
    let scale: CGFloat

    var body: some View {
        Text(line)
            .font(.consoleMono(size: Theme.FontSize.ticker, scale: scale))
            .tracking(Theme.tracking(Theme.Tracking.ticker, size: Theme.FontSize.ticker, scale: scale))
            .lineLimit(1)
    }
}

/// What the ticker strip shows: its layer is redrawn only when this changes. The text fixes the tones too (each word
/// has one tone).
private struct TickerKey: Hashable {
    let text: String
    let scale: CGFloat
    let highContrast: Bool
}
