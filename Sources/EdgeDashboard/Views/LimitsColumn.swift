import SwiftUI
import DashboardCore

/// Subscription limits: per provider a ring for the 5h window and a bar for the week.
struct LimitsColumn: View {
    let limits: [Provider: ProviderLimitDisplay]
    let now: Date
    let scale: CGFloat
    /// `.horizontal` places providers side by side when they fit, stacked otherwise (single-column layout).
    var axis: Axis = .vertical

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            SectionLabel(Copy.limitsTitle, scale: scale)
            if axis == .horizontal {
                ViewThatFits(in: .horizontal) {
                    providers(.horizontal)
                    providers(.vertical)
                }
            } else {
                providers(.vertical)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func providers(_ axis: Axis) -> some View {
        let spacing = Theme.Size.sectionGap * scale
        let layout = axis == .vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        return layout {
            ForEach(Provider.allCases, id: \.self) { provider in
                if let display = limits[provider] {
                    ProviderLimitView(provider: provider, display: display, now: now, scale: scale)
                }
            }
        }
    }
}

private struct ProviderLimitView: View {
    let provider: Provider
    let display: ProviderLimitDisplay
    let now: Date
    let scale: CGFloat

    var body: some View {
        let color = Theme.Palette.provider(provider)
        HStack(spacing: Theme.Size.ringTextGap * scale) {
            LimitRing(fraction: display.fiveHour.fillFraction, value: LimitText.value(display.fiveHour), color: color, scale: scale)
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) {
                Text(Copy.providerName(provider))
                    .font(.dashboard(Theme.FontSize.title, scale: scale, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(LimitText.fiveHourDetail(display.fiveHour, now: now))
                    .foregroundStyle(Theme.Palette.textMuted)
                WeeklyBar(fraction: display.weekly.fillFraction, color: color, scale: scale)
                Text(LimitText.weeklyDetail(display.weekly))
                    .foregroundStyle(Theme.Palette.textMuted)
            }
            .font(.dashboard(Theme.FontSize.body, scale: scale))
            .lineLimit(1)
        }
    }
}

private struct LimitRing: View {
    let fraction: Double
    let value: String
    let color: Color
    let scale: CGFloat

    var body: some View {
        let lineWidth = Theme.Size.ringLineWidth * scale
        ZStack {
            Circle().stroke(Theme.Palette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(Theme.ringStartDegrees))
            Text(value)
                .font(.dashboard(Theme.FontSize.ringValue, scale: scale, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
        }
        .padding(lineWidth / 2)
        .frame(width: Theme.Size.ringDiameter * scale, height: Theme.Size.ringDiameter * scale)
    }
}

private struct WeeklyBar: View {
    let fraction: Double
    let color: Color
    let scale: CGFloat

    var body: some View {
        let width = Theme.Size.weeklyBarWidth * scale
        Capsule()
            .fill(Theme.Palette.track)
            .overlay(alignment: .leading) {
                Capsule().fill(color).frame(width: width * fraction)
            }
            .frame(width: width, height: Theme.Size.weeklyBarHeight * scale)
    }
}

/// Text shown for each limit state: official %, "~42%" when observed long ago, "~0%" after a reset, "n/d" without data.
private enum LimitText {
    static func value(_ display: LimitDisplay) -> String {
        switch display {
        case .official(let percent, _): PercentFormatter.whole(percent)
        case .estimated(let percent, _): Copy.approximate(PercentFormatter.whole(percent))
        case .resetSinceObserved: Copy.approxZero
        case .unavailable: Copy.unavailable
        }
    }

    static func fiveHourDetail(_ display: LimitDisplay, now: Date) -> String {
        switch display {
        case .official(_, let resetsAt), .estimated(_, let resetsAt):
            Copy.fiveHourWindow + Copy.separator + Copy.resetIn(DurationFormatter.short(resetsAt.timeIntervalSince(now)))
        case .resetSinceObserved: Copy.fiveHourWindow + Copy.separator + Copy.resetDone
        case .unavailable(let tokens): Copy.recentFiveHourTokens(TokenFormatter.compact(tokens))
        }
    }

    static func weeklyDetail(_ display: LimitDisplay) -> String {
        switch display {
        case .unavailable(let tokens):
            Copy.week + " " + Copy.unavailable + Copy.separator + Copy.recentWeekTokens(TokenFormatter.compact(tokens))
        default: Copy.week + " " + value(display)
        }
    }
}
