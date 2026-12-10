import CoreGraphics

/// How the center column shares its height between the session list and the Activity Stream under it (design §3).
/// The list has priority: the stream takes what the list's ideal height leaves over. Pure arithmetic on heights
/// already scaled to the layout; the App's column layout measures the list and places both.
public enum ActivityRoom {
    /// The heights the rule works with, in the layout's points.
    public struct Metrics: Equatable, Sendable {
        /// Least leftover for the stream to open by default.
        public let minimum: CGFloat
        /// Between the list and the stream.
        public let gap: CGFloat
        /// What a stream opened by hand always leaves the list: its header and one row.
        public let listFloor: CGFloat
        /// The least an open stream needs: its header and one row.
        public let openMinimum: CGFloat

        public init(minimum: CGFloat, gap: CGFloat, listFloor: CGFloat, openMinimum: CGFloat) {
            self.minimum = minimum
            self.gap = gap
            self.listFloor = listFloor
            self.openMinimum = openMinimum
        }
    }

    /// The open stream's height, or `nil` for a collapsed stream (its header alone, right under the list).
    /// - `savedChoice`: the user's last open / close, kept in every layout; `nil` until the first one.
    /// - `opensByDefault`: without a saved choice the stream opens only here (the wide layout), and only when the
    ///   leftover reaches `metrics.minimum`.
    /// Open, it takes all the leftover (at least `minimum`, so no empty band stays under it), never past the list's
    /// `listFloor`; with less than `openMinimum` it stays collapsed.
    public static func streamHeight(
        column: CGFloat, listIdeal: CGFloat, metrics: Metrics, savedChoice: Bool?, opensByDefault: Bool
    ) -> CGFloat? {
        let leftover = column - listIdeal - metrics.gap
        guard savedChoice ?? (opensByDefault && leftover >= metrics.minimum) else { return nil }
        let height = min(max(leftover, metrics.minimum), column - metrics.listFloor - metrics.gap)
        return height >= metrics.openMinimum ? height : nil
    }
}
