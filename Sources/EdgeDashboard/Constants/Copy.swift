import Foundation
import DashboardCore

/// Every user-visible string of the dashboard (English UI).
enum Copy {
    static let statsTitle = "Tokens, last \(AppConstants.statsDays) days"
    static let today = "Today"
    /// Under the token chart's first day: "-13D" for 14 days.
    static func chartStart(days: Int) -> String { "-\(days - 1)d" }
    static let topProjects = "top"
    /// Marks an estimated value: "~42%" (spec §7b).
    static let approximatePrefix = "~"
    static let separator = " · "
    /// Between items laid out with their own spacing: "66% · RESETS IN 3D".
    static let middleDot = "·"
    /// Between a section title and its counts: "Sessions // 2 waiting".
    static let labelSeparator = " // "
    /// Between the parts of an accessibility label, read as a pause: "Inactive and ended (3), 1 error".
    static let accessibilityListSeparator = ", "

    // App shell
    static let appName = "Edge Agent Dashboard"
    static let firstImport = "First import of the logs…"
    static let showWindow = "Show Window"
    static let keepDisplaysAwake = "Keep Displays Awake"
    static let refreshNow = "Refresh Now"
    static let quit = "Quit"
    static let anthropicLimitsToggle = "Read Limits from Anthropic"
    static let settings = "Settings…"
    static let fullScreen = "Full Screen"

    // Settings window
    static let settingsTitle = "Settings"
    static let appearanceSection = "Appearance"
    static let providersSection = "Providers"
    static let anthropicSection = "Anthropic Limits"
    static let supervisionSection = "Supervision"
    static let supervisionToggle = "Follow the most urgent session automatically"
    static let anthropicRenewalNote = """
        Reads the limits from \(AnthropicUsageKeys.host) with the Claude Code login. When the Claude Code token in the \
        Keychain expires, the dashboard renews it from \(ClaudeOAuthKeys.tokenHost), as Claude Code does. Uncheck \
        to stop reading the limits and renewing the token.
        """
    /// Window mode picker (settings) and the menu section of the mode items.
    static let windowSetting = "Window"
    static let fullOpacity = "Full Opacity"
    static let backgroundSetting = "Background"
    static let opacitySetting = "Opacity"
    static let blurSetting = "Blur"
    static let opacityFloorNote =
        "Without blur, opacity stays at \(PercentFormatter.whole(fraction: AppearanceDefaults.unblurredMinimumOpacity)) or more, for legibility."
    static let animationSetting = "Animations"

    static func backgroundStyle(_ style: BackgroundStyle) -> String {
        switch style {
        case .solid: "Solid"
        case .translucent: "Translucent"
        }
    }

    /// `.window` keeps its saved raw value and is called "Standard".
    static func windowMode(_ mode: WindowMode) -> String {
        switch mode {
        case .edge: "Edge"
        case .window: "Standard"
        case .floating: "Floating"
        }
    }

    static func showProvider(_ provider: Provider) -> String { "Show \(providerName(provider))" }

    static func animationStyle(_ style: AnimationStyle) -> String {
        switch style {
        case .live: "Live"
        case .still: "Still"
        }
    }

    static func providerName(_ provider: Provider) -> String {
        switch provider {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }

    /// Menu status of the Anthropic limits: the status, then — after a failure that followed a success — a second
    /// line with the last update, so the reason and the age of the shown limits are both visible.
    static func anthropicLimitsLines(status: UsagePollStatus, lastSuccess: Date?, now: Date) -> [String] {
        let statusLine = anthropicLimitsStatus(status, now: now)
        guard let lastUpdate = status.lastUpdateToShow(lastSuccess: lastSuccess) else { return [statusLine] }
        return [statusLine, "Last update \(updateTime(lastUpdate, now: now))"]
    }

    static func anthropicLimitsStatus(_ status: UsagePollStatus, now: Date) -> String {
        switch status {
        case .waiting: "Anthropic limits: waiting…"
        case .updated(let date): "Anthropic limits: updated \(updateTime(date, now: now))"
        case .tokenMissing: "Anthropic limits: Claude Code token not found"
        case .tokenExpired: "Anthropic limits: token expired, run `claude` to renew it"
        case .refreshRejected: "Anthropic limits: login expired, run `claude` in Terminal and log in"
        case .tokenUnsaved: "Anthropic limits: token renewed but not saved, run `claude` in Terminal and log in"
        case .cannotSave: "Anthropic limits: cannot save the renewed token in the Keychain"
        case .unauthorized: "Anthropic limits: access denied, run `claude` to renew the login"
        case .unrecognized: "Anthropic limits: unrecognized response"
        case .offline: "Anthropic limits: network unavailable, retrying"
        case .disabled: "Anthropic limits: off"
        }
    }

    /// "at 09:05", "yesterday at 23:59", "on 30/11 at 14:07" (`UsageUpdateStampFormatter` decides the day).
    static func updateTime(_ date: Date, now: Date) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: date, now: now)
        switch stamp.day {
        case .today: return "at \(stamp.time)"
        case .yesterday: return "yesterday at \(stamp.time)"
        case .date(let day): return "on \(day) at \(stamp.time)"
        }
    }

    static func staleData(_ reason: String) -> String { "data not updated: \(reason)" }
    static func resetIn(_ duration: String) -> String { "resets in \(duration)" }
}
