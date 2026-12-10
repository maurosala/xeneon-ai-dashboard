import SwiftUI
import DashboardCore

/// The ring's window, the card's middle row: a ring filled with the remaining share (its window, "5H" or "7D", in
/// the center), "REMAINING" over the value (the card's most prominent text) and the reset, then the burn box. A
/// passed reset reads "awaiting update" in place of the value; no data reads "—" and "Not available".
struct QuotaRingSection: View {
    let provider: Provider
    let window: LimitDisplay
    let kind: LimitWindowKind
    /// The ring window's burn (`QuotaBurn.shown`); nil shows "—".
    let burn: QuotaBurn?
    let now: Date
    let scale: CGFloat

    private var color: Color { Theme.Palette.provider(provider) }

    var body: some View {
        HStack(spacing: Theme.Quota.middleGap * scale) {
            QuotaRing(fraction: window.remainingFraction, label: Copy.windowLabel(kind), color: color, scale: scale)
            readout
                .lineLimit(1)
                // The readout's whole width first: the burn box takes what is left.
                .layoutPriority(1)
            QuotaBurnBox(burn: burn, color: color, scale: scale)
        }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Copy.remaining)
                .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
                .textCase(.uppercase)
            value
            if let reset = QuotaText.reset(window, now: now) {
                Text(reset)
                    .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
                    .textCase(.uppercase)
            }
        }
    }

    @ViewBuilder
    private var value: some View {
        if case .resetSinceObserved = window {
            Text(Copy.awaitingUpdate)
                .consoleMono(Theme.Quota.awaitingFont, tracking: Theme.Quota.metaTracking, scale: scale, weight: .bold)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.ice)
                .lineLimit(Theme.Quota.awaitingLineLimit)
                .minimumScaleFactor(Theme.Quota.awaitingMinimumScale)
                .fixedSize(horizontal: false, vertical: true)
        } else if let remaining = QuotaText.remaining(window) {
            Text(remaining)
                .font(.consoleDisplay(size: Theme.Quota.valueFont, scale: scale, weight: .bold))
                .foregroundStyle(color)
                .padding(.vertical, -Theme.Quota.valueLineTrim * scale)
        } else {
            Text(Copy.missingValue)
                .font(.consoleDisplay(size: Theme.Quota.valueFont, scale: scale, weight: .bold))
                .padding(.vertical, -Theme.Quota.valueLineTrim * scale)
        }
    }
}

/// The ring: a faint full track and, from 12 o'clock clockwise, an arc in `color` for the remaining share; the
/// window's label in the center. The arc moves only on a value change (event transition).
private struct QuotaRing: View {
    let fraction: Double
    let label: String
    let color: Color
    let scale: CGFloat

    var body: some View {
        let box = Theme.Quota.ringBox * scale
        let lineWidth = box / 2 * Theme.Quota.ringLineShare
        let diameter = box * Theme.Quota.ringRadiusShare
        ZStack {
            Circle()
                .stroke(Theme.Palette.borderBase.opacity(Theme.Quota.ringTrackOpacity), lineWidth: lineWidth)
                .frame(width: diameter, height: diameter)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(Theme.Quota.ringStartDegrees))
                .frame(width: diameter, height: diameter)
                .eventAnimation(value: fraction)
            Text(label)
                .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale, weight: .bold)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
        }
        .frame(width: box, height: box)
    }
}
