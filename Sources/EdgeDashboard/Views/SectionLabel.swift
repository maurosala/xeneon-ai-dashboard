import SwiftUI

/// HUD section heading: a luminous dash, then uppercase mono text with wide tracking.
/// "SESSIONI // 2 ASPETTANO TE · 3 AL LAVORO": `title`, then the `hot` segment in the warm color (the waiting
/// count), then the `rest`. Each part is optional; the narrow layout's headers have no title.
struct SectionLabel: View {
    let title: String?
    let hot: String?
    let rest: [String]
    let scale: CGFloat

    init(_ title: String, scale: CGFloat) {
        self.init(title: title, scale: scale)
    }

    init(title: String?, hot: String? = nil, rest: [String] = [], scale: CGFloat) {
        self.title = title
        self.hot = hot
        self.rest = rest
        self.scale = scale
    }

    var body: some View {
        HStack(spacing: Theme.Size.labelDashGap * scale) {
            Rectangle()
                .fill(Theme.Palette.label)
                .frame(width: Theme.Size.labelDashWidth * scale, height: Theme.Size.labelDashHeight * scale)
                .shadow(color: Theme.Palette.label, radius: Theme.Size.labelDashGlow * scale)
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    text(segment)
                }
            }
            .font(.hudMono(size: Theme.FontSize.label, scale: scale))
            .tracking(Theme.tracking(Theme.Tracking.label, size: Theme.FontSize.label, scale: scale))
            .textCase(.uppercase)
            .lineLimit(1)
        }
    }

    private enum Segment {
        case plain(String)
        case hot(String)
        case separator(String)
    }

    /// Title, then " // " before the counts, which are separated by " · ".
    private var segments: [Segment] {
        let counts: [Segment] = (hot.map { [.hot($0)] } ?? []) + rest.map(Segment.plain)
        var segments: [Segment] = title.map { [.plain($0)] } ?? []
        for (index, count) in counts.enumerated() {
            if index > 0 {
                segments.append(.separator(Copy.separator))
            } else if !segments.isEmpty {
                segments.append(.separator(Copy.labelSeparator))
            }
            segments.append(count)
        }
        return segments
    }

    @ViewBuilder
    private func text(_ segment: Segment) -> some View {
        switch segment {
        case .plain(let value):
            Text(value)
                .foregroundStyle(Theme.Palette.label)
                .shadow(color: Theme.Palette.labelGlow, radius: Theme.Size.labelTextGlow * scale)
        case .hot(let value):
            Text(value)
                .foregroundStyle(Theme.Palette.waiting)
                .shadow(color: Theme.Palette.hotGlow, radius: Theme.Size.labelHotGlow * scale)
        case .separator(let value):
            Text(value).foregroundStyle(Theme.Palette.textMuted)
        }
    }
}
