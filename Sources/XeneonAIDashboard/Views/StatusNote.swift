import SwiftUI

/// "First import of the logs…" while importing; "data not updated: …" after a failed ingestion.
struct StatusNote: View {
    let isImporting: Bool
    let error: String?
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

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
        .font(.consoleMono(size: Theme.FontSize.label, scale: scale))
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .lineLimit(1)
    }
}
