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
            header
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
            .hudMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
            .foregroundStyle(Theme.Palette.textMuted)
            .frame(height: overflowHeight)
    }

    /// "SESSIONI // 2 ASPETTANO TE · 3 AL LAVORO"; the waiting count is hot only when someone waits.
    private var header: SectionLabel {
        let counts = state.headerCounts(for: filter)
        let waiting = counts.first { $0.kind == .waiting && $0.value > 0 }
        return SectionLabel(
            title: filter == .all ? Copy.sessionsTitle : nil,
            hot: waiting.map { Copy.waitingCount($0.value) },
            rest: counts.filter { $0 != waiting }.map(Self.text),
            scale: scale
        )
    }

    private static func text(_ count: SessionCount) -> String {
        switch count.kind {
        case .waiting: Copy.waitingCount(count.value)
        case .working: Copy.workingCount(count.value)
        case .idle: Copy.idleCount(count.value)
        }
    }
}
