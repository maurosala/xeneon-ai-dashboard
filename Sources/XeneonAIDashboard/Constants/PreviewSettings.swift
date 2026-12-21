import AppKit
import DashboardCore

/// Debug command `XeneonAIDashboard --render-preview <dir>`: JPEG snapshots of the dashboard (the docs screenshots).
enum PreviewSettings {
    static let argument = "--render-preview"
    static let filePrefix = "dashboard-"
    /// JPEG, not PNG: the textured console background (grid, glows) compresses poorly as PNG (about 1,8 MB
    /// per 2560×720 frame even at 1×), so the docs screenshots would bloat the repository.
    static let fileType: NSBitmapImageRep.FileType = .jpeg
    static let fileExtension = "jpg"
    /// No visible artifacts on the thin console lines (checked on native-pixel crops) and the ten snapshots stay near 2 MB.
    static let jpegQuality = 0.8
    /// Pixel density of the snapshots: 1 pixel per point keeps the docs screenshots small.
    static let displayScale: CGFloat = 1
    /// In-memory defaults of the snapshots (`register` only, never written): the views' `@AppStorage` reads the
    /// variant's group state from here, not from the app's preferences.
    static let appStorageSuite = "XeneonAIDashboardPreview"

    static let wide = CGSize(width: 2560, height: 720)
    /// The Edge at half size.
    static let half = CGSize(width: 1280, height: 360)
    static let medium = CGSize(width: 1440, height: 900)
    static let narrow = CGSize(width: 600, height: 900)
    /// The Edge's width in a taller window: the quota cards keep their 720 size, with free space below.
    static let tall = CGSize(width: 2560, height: 1000)

    /// Every layout with the sample data following the most urgent request (group open, so ended and failed rows
    /// show), plus: the Edge's width 1000 high (quota cards at their 720 size) and the first-launch window; the
    /// degraded data; Codex signed out of its app-server (status line under its reading); Antigravity
    /// with two model groups (on the Edge with the compact cards, and medium); the peak of the waiting pulse (half of
    /// `HUDTiming.pulsePeriod`); the detail of a pinned request (group closed, showing its header); the medium panel
    /// over the sessions on the statistics (STATISTICS lit); the single-column detail of a working session; the
    /// session list filtered to Claude by its quota card (outlined card, "ONLY CLAUDE"); on the Edge and at half
    /// size, the request texts pinned: two questions with their options, a plan cut at `Theme.Detail.planLines`
    /// lines and the `rate_limit` error (the permission's command shows in the following snapshots). Supervision: on
    /// the Edge and at half size, MANUAL on a working session with two unseen requests (NEW, NEEDS YOU outlined, SHOW
    /// MOST URGENT amber) and a recent error (ERRORS); on the Edge and at half size, the overview with supervision
    /// off, and on the Edge with the degraded data (its sources lines). At half size with "Still": the ticker
    /// standing still, newest events first, cut at the tail. On the Edge with five sessions: the Activity Stream open
    /// in the room the list leaves over. The richer detail, on the Edge and at half size: a working session (its
    /// tokens of today and RECENT ACTIVITY), a ready answer, a recent Codex error, and the working
    /// session with TECHNICAL open on the Edge and at the Edge's width 1000 high.
    static let variants: [PreviewVariant] = [
        PreviewVariant(size: wide),
        PreviewVariant(size: wide, suffix: "-room"),
        PreviewVariant(size: half, suffix: "-room"),
        PreviewVariant(size: narrow, suffix: "-room"),
        PreviewVariant(size: half),
        PreviewVariant(size: medium),
        PreviewVariant(size: narrow),
        PreviewVariant(size: ShellSettings.windowMinContentSize),
        PreviewVariant(size: tall, suffix: "-tall"),
        PreviewVariant(size: ShellSettings.windowDefaultSize, suffix: "-default"),
        PreviewVariant(size: wide, suffix: "-unavailable", state: .sampleDegraded),
        PreviewVariant(size: wide, suffix: "-codex-login", state: .sampleCodexLogin),
        PreviewVariant(size: wide, suffix: "-antigravity-groups", state: .sampleAntigravityGroups),
        PreviewVariant(size: medium, suffix: "-antigravity-groups", state: .sampleAntigravityGroups),
        PreviewVariant(size: wide, suffix: "-pulse", phase: HUDPhase(elapsed: HUDTiming.pulsePeriod / 2)),
        PreviewVariant(
            size: wide, suffix: "-detail-request", detailMode: .pinned(sessionID: PreviewData.questionID),
            expandsInactiveGroup: false
        ),
        PreviewVariant(size: medium, suffix: "-detail", detailMode: .statistics, presentsDetail: true),
        PreviewVariant(
            size: narrow, suffix: "-detail", detailMode: .pinned(sessionID: PreviewData.workingID), presentsDetail: true
        ),
        PreviewVariant(size: wide, suffix: "-filter-claude", presentsFilter: .claude),
        PreviewVariant(size: wide, suffix: "-contrast", increaseContrast: true),
        PreviewVariant(
            size: half, suffix: "-detail-request", detailMode: .pinned(sessionID: PreviewData.questionID),
            expandsInactiveGroup: false
        ),
        PreviewVariant(size: wide, suffix: "-detail-plan", detailMode: .pinned(sessionID: PreviewData.planID)),
        PreviewVariant(size: half, suffix: "-detail-plan", detailMode: .pinned(sessionID: PreviewData.planID)),
        PreviewVariant(size: wide, suffix: "-detail-failure", detailMode: .pinned(sessionID: PreviewData.failureID)),
        PreviewVariant(size: half, suffix: "-detail-failure", detailMode: .pinned(sessionID: PreviewData.failureID)),
        manualAlert(wide),
        manualAlert(half),
        PreviewVariant(size: wide, suffix: "-overview", detailMode: .overview, supervisionEnabled: false),
        PreviewVariant(size: half, suffix: "-overview", detailMode: .overview, supervisionEnabled: false),
        PreviewVariant(
            size: wide, suffix: "-overview-unavailable", state: .sampleDegraded, detailMode: .overview,
            supervisionEnabled: false
        ),
        PreviewVariant(size: half, suffix: "-still", stopsMotion: true),
        PreviewVariant(
            size: wide, suffix: "-activity", state: DashboardState.sampleQuiet.withRequests(PreviewData.requests)
        ),
    ] + [wide, half].flatMap(sessionDetails) + [wide, tall].map(technicalDetail)

    /// The working session's detail with TECHNICAL open.
    private static func technicalDetail(_ size: CGSize) -> PreviewVariant {
        PreviewVariant(
            size: size, suffix: "-detail-technical", detailMode: .pinned(sessionID: PreviewData.workingID),
            expandsTechnical: true
        )
    }

    /// The working, ready and recent-error details, pinned.
    private static func sessionDetails(_ size: CGSize) -> [PreviewVariant] {
        [
            PreviewVariant(
                size: size, suffix: "-detail-working", detailMode: .pinned(sessionID: PreviewData.workingID)
            ),
            PreviewVariant(size: size, suffix: "-detail-ready", detailMode: .pinned(sessionID: PreviewData.readyID)),
            PreviewVariant(
                size: size, suffix: "-detail-error",
                state: DashboardState.sampleAlert.withRequests(PreviewData.requests),
                detailMode: .pinned(sessionID: PreviewData.recentErrorID)
            ),
        ]
    }

    private static func manualAlert(_ size: CGSize) -> PreviewVariant {
        PreviewVariant(
            size: size, suffix: "-manual-alert", state: DashboardState.sampleAlert.withRequests(PreviewData.requests),
            detailMode: .pinned(sessionID: PreviewData.workingID),
            attention: PreviewData.alertAttention
        )
    }
}
