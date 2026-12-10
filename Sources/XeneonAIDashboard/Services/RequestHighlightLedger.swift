import SwiftUI
import DashboardCore

/// The requests whose NEW tag already glowed (`RequestHighlights`), for the whole app run: a row rebuilt by a layout
/// change or a reopened detail does not glow again. Owned by `DashboardViewModel`, handed to the tags through
/// `\.requestHighlights`. In memory only.
@MainActor
final class RequestHighlightLedger {
    private var highlights = RequestHighlights()

    /// - Returns: whether `request` had not glowed yet; from now on it has.
    func claim(_ request: RequestKey) -> Bool {
        highlights.claim(request)
    }
}

extension EnvironmentValues {
    /// Set by `DashboardScreen`; `nil` in the snapshots, where nothing glows.
    @Entry var requestHighlights: RequestHighlightLedger?
}
