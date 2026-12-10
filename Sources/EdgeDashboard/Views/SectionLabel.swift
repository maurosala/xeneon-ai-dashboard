import SwiftUI

/// Console section heading: a thin dash, then uppercase mono text with wide tracking, and optionally a value at the
/// trailing edge.
/// "SESSIONS ON THIS MAC // 1 WAITING · 1 READY · 2 WORKING": `title`, then the `counts`, each in its tone
/// (amber only for "waiting"). Both parts are optional; the title goes first when the line does not fit. The title
/// is secondary text unless `titleTone` says otherwise ("ATTENTION REQUIRED" in amber).
struct SectionLabel: View {
    let title: String?
    let titleTone: LabelTone
    let counts: [LabelCount]
    let trailing: String?
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    init(_ title: String, tone: LabelTone = .plain, scale: CGFloat) {
        self.init(title: title, titleTone: tone, scale: scale)
    }

    init(title: String?, titleTone: LabelTone = .plain, counts: [LabelCount] = [], trailing: String? = nil, scale: CGFloat) {
        self.title = title
        self.titleTone = titleTone
        self.counts = counts
        self.trailing = trailing
        self.scale = scale
    }

    var body: some View {
        HStack(spacing: Theme.Component.sectionGap * scale) {
            Rectangle()
                .fill(Theme.Palette.secondaryText(highContrast: increaseContrast))
                .frame(
                    width: Theme.Component.sectionDashWidth * scale, height: Theme.Component.sectionDashHeight * scale
                )
            ViewThatFits(in: .horizontal) {
                line(segments(withTitle: true))
                line(segments(withTitle: false))
            }
            .font(.consoleMono(size: Theme.Component.sectionFont, scale: scale, weight: .bold))
            .tracking(Theme.tracking(Theme.Component.sectionTracking, size: Theme.Component.sectionFont, scale: scale))
            .textCase(.uppercase)
            .lineLimit(1)
            if let trailing {
                Spacer(minLength: Theme.Component.sectionTrailingGap * scale)
                Text(trailing)
                    .font(.consoleMono(size: Theme.Component.sectionFont, scale: scale, weight: .bold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
            }
        }
    }

    private enum Segment {
        case text(String, LabelTone)
        case separator(String)
    }

    private func line(_ segments: [Segment]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                text(segment)
            }
        }
    }

    /// Title, then " // " before the counts, which are separated by " · ". Without the title when the line does not
    /// fit (narrow zones): the counts matter more than the zone's name.
    private func segments(withTitle: Bool) -> [Segment] {
        let showsTitle = withTitle || counts.isEmpty
        var segments: [Segment] = showsTitle ? title.map { [.text($0, titleTone)] } ?? [] : []
        for (index, count) in counts.enumerated() {
            if index > 0 {
                segments.append(.separator(Copy.separator))
            } else if !segments.isEmpty {
                segments.append(.separator(Copy.labelSeparator))
            }
            segments.append(.text(count.text, count.tone))
        }
        return segments
    }

    @ViewBuilder
    private func text(_ segment: Segment) -> some View {
        switch segment {
        case .text(let value, let tone):
            Text(value).foregroundStyle(color(tone))
        case .separator(let value):
            Text(value).foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        }
    }

    private func color(_ tone: LabelTone) -> Color {
        switch tone {
        case .plain: Theme.Palette.secondaryText(highContrast: increaseContrast)
        case .hot: Theme.Palette.waiting
        case .ready: Theme.Palette.ready
        case .error: Theme.Palette.error
        }
    }
}
