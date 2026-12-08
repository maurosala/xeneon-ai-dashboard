import CoreGraphics

/// Brings back a Standard or Floating window left out of reach, e.g. on a display that was disconnected.
public enum WindowRescue {
    /// `nil` when `frame` shows at least `AppConstants.windowMinimumVisibleSpan` on one of `screens` (or there are no
    /// screens). Otherwise the frame moved to the centre of `target`, shrunk to fit it. All rects in the same space.
    public static func relocated(_ frame: CGRect, screens: [CGRect], target: CGRect) -> CGRect? {
        guard !screens.isEmpty, !screens.contains(where: { isReachable(frame, on: $0) }) else { return nil }
        let size = CGSize(width: min(frame.width, target.width), height: min(frame.height, target.height))
        let origin = CGPoint(x: target.midX - size.width / 2, y: target.midY - size.height / 2)
        return CGRect(origin: origin, size: size)
    }

    private static func isReachable(_ frame: CGRect, on screen: CGRect) -> Bool {
        let visible = frame.intersection(screen)
        let span = AppConstants.windowMinimumVisibleSpan
        return !visible.isNull && visible.width >= span.width && visible.height >= span.height
    }
}
