import SwiftUI
import DashboardCore

/// The strip along the bottom: the ticker of recent events (not in the narrow layout), the status note while
/// importing or after a failed ingestion, and on the right the sync indicator.
struct TickerBar: View {
    /// Projected (`VisibleProjection`).
    let state: DashboardState
    let readyCount: Int
    let now: Date
    let showsTicker: Bool
    let isImporting: Bool
    /// Widest the status note may grow before truncating.
    let statusMaxWidth: CGFloat
    let scale: CGFloat

    var body: some View {
        HStack(spacing: Theme.Size.columnGap * scale) {
            if showsTicker {
                TelemetryTicker(
                    items: ActivityLine.tickerItems(
                        events: state.activity, state: state, readyCount: readyCount, now: now, calendar: .autoupdatingCurrent
                    ),
                    text: ActivityLine.ticker(events: state.activity, state: state, readyCount: readyCount, now: now, calendar: .autoupdatingCurrent),
                    scale: scale
                )
            } else {
                Spacer(minLength: 0)
            }
            if isImporting || state.ingestionError != nil {
                StatusNote(isImporting: isImporting, error: state.ingestionError, scale: scale)
                    .frame(maxWidth: statusMaxWidth, alignment: .trailing)
            }
            SyncIndicator(stale: StaleDataIndicator.providers(in: state, now: now), scale: scale)
        }
    }
}

/// "● SYNCED" in the ready colour while no visible provider's data is degraded; "● STALE · CLAUDE · CODEX" in amber
/// otherwise (`StaleDataIndicator`: the same rule and names as the old top-bar note).
struct SyncIndicator: View {
    /// The providers with degraded data, `nil` when none.
    let stale: [Provider]?
    let scale: CGFloat

    var body: some View {
        Text(stale.map(Copy.syncStale) ?? Copy.synced)
            .consoleMono(Theme.FontSize.ticker, tracking: Theme.Tracking.ticker, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(stale == nil ? Theme.Palette.ready : Theme.Palette.waiting)
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stale.map(Copy.syncStaleLabel) ?? Copy.syncedLabel)
    }
}
