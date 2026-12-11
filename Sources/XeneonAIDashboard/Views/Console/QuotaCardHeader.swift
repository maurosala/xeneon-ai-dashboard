import SwiftUI
import DashboardCore

/// A card's header line: a dot and the provider name in its colour, then the card's tags; at the right, the time of
/// the reading ("14:47", "YESTERDAY 23:40"). When the tags do not fit they drop under the name; the time stays on the
/// name's line, and the name never truncates.
struct QuotaCardHeader: View {
    let provider: Provider
    var isDivergent = false
    /// The model group the ring shows (`ProviderLimitDisplay.primaryGroupName`); nil shows nothing.
    var groupName: String?
    /// `QuotaText.stamp`; nil shows nothing (no reading: the card's status line says so).
    var stamp: String?
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Quota.headerGap * scale) {
                name
                tags
                Spacer(minLength: 0)
                trailing
            }
            VStack(alignment: .leading, spacing: Theme.Quota.headerLineGap * scale) {
                HStack(spacing: Theme.Quota.headerGap * scale) {
                    name
                    Spacer(minLength: 0)
                    trailing
                }
                tags
            }
        }
    }

    private var name: some View {
        let color = Theme.Palette.provider(provider)
        return HStack(spacing: Theme.Quota.headerGap * scale) {
            StatusDot(color: color, pulses: false, scale: scale)
            Text(Copy.providerName(provider))
                .consoleDisplay(Theme.Quota.nameFont, tracking: Theme.Quota.nameTracking, scale: scale)
                .textCase(.uppercase)
                .foregroundStyle(color)
                .fixedSize()
        }
    }

    @ViewBuilder
    private var tags: some View {
        if groupName != nil || isDivergent {
            HStack(spacing: Theme.Quota.headerGap * scale) {
                if let groupName {
                    Text(groupName)
                        .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                QuotaTags(isDivergent: isDivergent, scale: scale)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if let stamp {
            Text(stamp)
                .textCase(.uppercase)
                .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
                .fixedSize()
        }
    }
}

/// The card's tags: "SOURCES DISAGREE" when two fresh readings disagree by more than the threshold.
struct QuotaTags: View {
    let isDivergent: Bool
    let scale: CGFloat
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        if isDivergent {
            let shape = RoundedRectangle(cornerRadius: Theme.Quota.tagRadius * scale, style: .continuous)
            let color = Theme.Palette.ice
            Text(Copy.divergentSources)
                .consoleMono(Theme.Component.tagFont, tracking: Theme.Component.tagTracking, scale: scale, weight: .bold)
                .textCase(.uppercase)
                .foregroundStyle(color)
                .padding(.horizontal, Theme.Quota.tagPaddingH * scale)
                .padding(.vertical, Theme.Quota.tagPaddingV * scale)
                .background { shape.fill(color.opacity(Theme.Quota.tagFillOpacity)) }
                .overlay {
                    shape.strokeBorder(
                        color.opacity(
                            increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.Quota.tagBorderOpacity
                        ),
                        lineWidth: Theme.Quota.tagBorder * scale
                    )
                }
                .fixedSize()
        }
    }
}
