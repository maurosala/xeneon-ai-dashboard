@testable import DashboardCore
import Foundation

extension DashboardEngine {
    /// What the app does for one refresh (`DashboardViewModel`): a pass, then the state.
    func refresh(now: Date, scope: IngestionScope = .all) async throws -> DashboardState {
        await ingest(now: now, scope: scope)
        return try rebuild(now: now)
    }
}
