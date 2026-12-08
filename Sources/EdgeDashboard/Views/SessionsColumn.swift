import SwiftUI
import DashboardCore

/// Session list with counts header; shows only the rows that fit, then "+N altre".
struct SessionsColumn: View {
    let state: DashboardState
    let filter: SessionFilter
    let now: Date
    let scale: CGFloat
    /// When set, the list hugs its rows up to this height instead of filling the space.
    var rowsHeightLimit: CGFloat?

    private var shown: [SessionSnapshot] { state.sessions.filter { filter.includes($0.state) } }
    private var rowHeight: CGFloat { Theme.Size.rowHeight * scale }
    private var spacing: CGFloat { Theme.Size.rowSpacing * scale }
    private var overflowHeight: CGFloat { Theme.Size.overflowHeight * scale }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            SectionLabel(parts: headerParts, scale: scale)
            GeometryReader { proxy in rows(fitting: proxy.size) }
                .frame(height: huggingHeight)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var huggingHeight: CGFloat? {
        guard let rowsHeightLimit else { return nil }
        let content = SessionListFit.contentHeight(rows: shown.count, rowHeight: rowHeight, spacing: spacing)
        return min(max(content, overflowHeight), rowsHeightLimit)
    }

    private func rows(fitting size: CGSize) -> some View {
        let visible = SessionListFit.visibleCount(
            total: shown.count, availableHeight: size.height, rowHeight: rowHeight, spacing: spacing, overflowHeight: overflowHeight
        )
        let hidden = shown.count - visible
        return VStack(alignment: .leading, spacing: spacing) {
            ForEach(shown.prefix(visible)) { session in
                SessionRow(session: session, now: now, scale: scale, width: size.width).frame(height: rowHeight)
            }
            if shown.isEmpty { footnote(Copy.noSessions) }
            if hidden > 0 { footnote(Copy.moreSessions(hidden)) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.dashboard(Theme.FontSize.body, scale: scale))
            .foregroundStyle(Theme.Palette.textMuted)
            .frame(height: overflowHeight)
    }

    private var headerParts: [SectionLabel.Part] {
        let counts = state.headerCounts(for: filter).map(Self.part)
        return filter == .all ? [SectionLabel.Part(text: Copy.sessionsTitle)] + counts : counts
    }

    private static func part(_ count: SessionCount) -> SectionLabel.Part {
        switch count.kind {
        case .waiting: SectionLabel.Part(text: Copy.waitingCount(count.value), color: Theme.Palette.waiting)
        case .working: SectionLabel.Part(text: Copy.workingCount(count.value))
        case .idle: SectionLabel.Part(text: Copy.idleCount(count.value))
        }
    }
}
