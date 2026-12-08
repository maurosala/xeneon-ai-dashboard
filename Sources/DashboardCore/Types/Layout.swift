import CoreGraphics

/// Dashboard shape chosen from the window size (spec §5).
public enum LayoutMode: Equatable, Sendable {
    /// Three zones at 20/50/30 of the usable width under a top bar: quotas | sessions | detail (the Xeneon Edge strip).
    case wide
    /// Two zones: quotas | sessions, with the detail as a panel over the sessions, opened by tapping a row.
    case medium
    /// One column, with the detail full height and a back button.
    case narrow
}

/// Where the dashboard window lives (spec §6). The raw value is what is saved in the preferences.
public enum WindowMode: String, CaseIterable, Sendable {
    /// Borderless, covering the Xeneon Edge screen.
    case edge
    /// A normal titled, resizable window on any screen.
    case window
    /// A window kept above the others without taking focus; suspended while full screen.
    case floating
}

/// The current window mode, and whether it is a fallback forced by the Edge disappearing.
public struct WindowPlacement: Equatable, Sendable {
    public let mode: WindowMode
    /// `true` only while in `.window` because the Edge vanished during `.edge`: the Edge coming back restores `.edge`.
    public let isDisplacedFromEdge: Bool
    /// `true` when launched in `.window` only because the preferred Edge was not there yet (Ruling R13).
    public let isAwaitingEdgeAtLaunch: Bool

    public init(mode: WindowMode, isDisplacedFromEdge: Bool = false, isAwaitingEdgeAtLaunch: Bool = false) {
        self.mode = mode
        self.isDisplacedFromEdge = isDisplacedFromEdge
        self.isAwaitingEdgeAtLaunch = isAwaitingEdgeAtLaunch
    }
}

public struct LayoutMetrics: Equatable, Sendable {
    public let mode: LayoutMode
    /// Multiplier applied to every base size designed for 2560×720.
    public let scale: CGFloat

    public init(mode: LayoutMode, scale: CGFloat) {
        self.mode = mode
        self.scale = scale
    }

    public static func make(for size: CGSize) -> LayoutMetrics {
        LayoutMetrics(mode: mode(for: size), scale: scale(for: size))
    }

    public func scaled(_ base: CGFloat) -> CGFloat { base * scale }

    private static func mode(for size: CGSize) -> LayoutMode {
        if size.height > 0, size.width / size.height >= AppConstants.wideAspectRatio { return .wide }
        return size.width >= AppConstants.mediumMinWidth ? .medium : .narrow
    }

    private static func scale(for size: CGSize) -> CGFloat {
        let raw = min(size.width / AppConstants.layoutReferenceWidth, size.height / AppConstants.layoutReferenceHeight)
        return min(max(raw, AppConstants.minLayoutScale), AppConstants.maxLayoutScale)
    }
}

/// How many session rows fit in a given height without cutting a row in half.
public enum SessionListFit {
    public static func contentHeight(rows: Int, rowHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        guard rows > 0 else { return 0 }
        return CGFloat(rows) * rowHeight + CGFloat(rows - 1) * spacing
    }

    /// All rows if they fit; otherwise as many as fit above an overflow line ("+N altre").
    public static func visibleCount(
        total: Int, availableHeight: CGFloat, rowHeight: CGFloat, spacing: CGFloat, overflowHeight: CGFloat
    ) -> Int {
        guard total > 0 else { return 0 }
        if contentHeight(rows: total, rowHeight: rowHeight, spacing: spacing) <= availableHeight { return total }
        let fitting = Int(((availableHeight - overflowHeight) / (rowHeight + spacing)).rounded(.down))
        return min(max(fitting, 0), total)
    }
}
