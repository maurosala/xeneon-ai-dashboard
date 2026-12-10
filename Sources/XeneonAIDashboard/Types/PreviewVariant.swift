import CoreGraphics
import DashboardCore

/// One `--render-preview` snapshot: its size, file-name suffix, data and the console state it shows.
struct PreviewVariant {
    let size: CGSize
    var suffix = ""
    /// The sample with the Claude request texts (`PreviewData.requests`), as the app shows them while running.
    var state = DashboardState.sample.withRequests(PreviewData.requests)
    /// The still frame by default; the pulse variant renders the peak of the waiting glow.
    var phase = HUDPhase.still
    /// "Still" animations (`\.stopsMotion`): the ticker stands still, cut at the tail.
    var stopsMotion = false
    /// "Aumenta contrasto" (`\.increaseContrast`): brighter secondary text, denser borders.
    var increaseContrast = false
    var detailMode = DetailMode.follow
    /// The "Supervision" preference the snapshot runs with.
    var supervisionEnabled = ConsolePreferences.defaultSupervisionEnabled
    /// What the user has seen: by default the dashboard just started, so no request is unseen.
    var attention = RequestAttention(launchedAt: PreviewData.referenceDate)
    /// The "Inactive and ended" group open (its saved state, collapsed by default in the app).
    var expandsInactiveGroup = true
    /// The detail's TECHNICAL section open (its saved state, collapsed by default in the app).
    var expandsTechnical = false
    /// The medium / narrow detail open.
    var presentsDetail = false
    /// The session list filtered to this provider, as after a tap on its quota card.
    var presentsFilter: Provider?
}
