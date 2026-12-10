import Foundation

/// The requests whose NEW tag already glowed (`HUDTiming.arrivalGlowDuration`): a row rebuilt by a layout change
/// does not glow again, a new request does. At most `AppConstants.requestHighlightMemory`, the oldest forgotten
/// first; in memory only.
public struct RequestHighlights: Sendable {
    private var claimed: BoundedSet<RequestKey>

    public init(limit: Int = AppConstants.requestHighlightMemory) {
        claimed = BoundedSet(limit: limit)
    }

    /// - Returns: whether `request` had not glowed yet; it is remembered as having glowed from now on.
    public mutating func claim(_ request: RequestKey) -> Bool {
        claimed.insert(request)
    }
}
