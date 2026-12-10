import SwiftUI

/// HUD section heading: a luminous dash, then uppercase mono text with wide tracking.
/// "SESSIONS ON THIS MAC // 1 WAITING · 1 READY · 2 WORKING": `title`, then the `counts`, each in its tone
/// (amber only for "waiting"). Both parts are optional; the title goes first when the line does not fit. The title
/// is plain cyan unless `titleTone` says otherwise ("ATTENTION REQUIRED" in amber).
struct SectionLabel: View {
    let title: String?
    let titleTone: LabelTone
    let counts: [LabelCount]
    let scale: CGFloat

    init(_ title: String, tone: LabelTone = .plain, scale: CGFloat) {
        self.init(title: title, titleTone: tone, scale: scale)
    }

    init(title: String?, titleTone: LabelTone = .plain, counts: [LabelCount] = [], scale: CGFloat) {
        self.title = title
        self.titleTone = titleTone
        self.counts = counts
        self.scale = scale
    }

    var body: some View {
        HStack(spacing: Theme.Size.labelDashGap * scale) {
            Rectangle()
                .fill(Theme.Palette.label)
                .frame(width: Theme.Size.labelDashWidth * scale, height: Theme.Size.labelDashHeight * scale)
                .shadow(color: Theme.Palette.label, radius: Theme.Size.labelDashGlow * scale)
            ViewThatFits(in: .horizontal) {
                line(segments(withTitle: true))
                line(segments(withTitle: false))
            }
            .font(.hudMono(size: Theme.FontSize.label, scale: scale))
            .tracking(Theme.tracking(Theme.Tracking.label, size: Theme.FontSize.label, scale: scale))
            .textCase(.uppercase)
            .lineLimit(1)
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
            let color = Self.color(tone)
            Text(value)
                .foregroundStyle(color)
                .shadow(color: color.opacity(Theme.Opacity.labelGlow), radius: Theme.Size.labelTextGlow * scale)
        case .separator(let value):
            Text(value).foregroundStyle(Theme.Palette.textMuted)
        }
    }

    private static func color(_ tone: LabelTone) -> Color {
        switch tone {
        case .plain: Theme.Palette.label
        case .hot: Theme.Palette.waiting
        case .ready: Theme.Palette.ready
        case .error: Theme.Palette.error
        }
    }
}
