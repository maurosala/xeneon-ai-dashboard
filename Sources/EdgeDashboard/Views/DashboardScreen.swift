import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` plus a small status note (first import, stale data) in the corner.
struct DashboardScreen: View {
    let model: DashboardViewModel

    var body: some View {
        DashboardView(state: model.state, now: model.now)
            .overlay(alignment: .bottomTrailing) {
                GeometryReader { proxy in
                    let scale = LayoutMetrics.make(for: proxy.size).scale
                    StatusNote(isImporting: model.isImporting, error: model.state.ingestionError, scale: scale)
                        .frame(maxWidth: proxy.size.width * Theme.Proportion.statusNoteMaxWidth, alignment: .trailing)
                        .padding(Theme.Size.statusNoteInset * scale)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomTrailing)
                }
            }
    }
}

/// "Primo import dei log…" while importing; "dati non aggiornati: …" after a failed ingestion.
private struct StatusNote: View {
    let isImporting: Bool
    let error: String?
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .trailing, spacing: Theme.Size.textLineGap * scale) {
            if isImporting {
                HStack(spacing: Theme.Size.legendGap * scale) {
                    ProgressView().controlSize(.small)
                    Text(Copy.firstImport)
                }
            }
            if let error {
                Label(Copy.staleData(error), systemImage: Theme.Symbol.warning)
                    .truncationMode(.middle)
            }
        }
        .font(.dashboard(Theme.FontSize.label, scale: scale))
        .foregroundStyle(Theme.Palette.textMuted)
        .lineLimit(1)
    }
}
