import SwiftUI
import DashboardCore

@main
struct EdgeDashboardApp: App {
    init() {
        PreviewRenderer.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            DashboardView(state: .sample, now: PreviewData.referenceDate)
        }
    }
}
