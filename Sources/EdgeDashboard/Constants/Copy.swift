import Foundation
import DashboardCore

/// Every user-visible string of the dashboard (Italian UI).
enum Copy {
    static let statsTitle = "Token ultimi \(AppConstants.statsDays) giorni"
    static let today = "Oggi"
    static let topProjects = "top"
    /// Marks an estimated value: "~42%" (spec §7b).
    static let approximatePrefix = "~"
    static let separator = " · "
    /// Between items laid out with their own spacing: "66% · RESET TRA 3G".
    static let middleDot = "·"
    /// Between a section title and its counts: "Sessioni // 2 aspettano te".
    static let labelSeparator = " // "

    // App shell
    static let appName = "Edge Agent Dashboard"
    static let firstImport = "Primo import dei log…"
    static let showWindow = "Mostra finestra"
    static let keepDisplaysAwake = "Schermi sempre accesi"
    static let refreshNow = "Aggiorna ora"
    static let quit = "Esci"
    static let anthropicLimitsToggle = "Leggi limiti da Anthropic"
    static let settings = "Impostazioni…"
    static let fullScreen = "Tutto schermo"

    // Settings window
    static let settingsTitle = "Impostazioni"
    static let appearanceSection = "Aspetto"
    static let providersSection = "Provider"
    static let anthropicSection = "Limiti Anthropic"
    static let anthropicRenewalNote = """
        Legge i limiti da \(AnthropicUsageKeys.host) con il login di Claude Code. Quando il token di Claude Code nel \
        Portachiavi scade, la dashboard lo rinnova da \(ClaudeOAuthKeys.tokenHost), come fa Claude Code. Togli la \
        spunta per non leggere i limiti e non rinnovare il token.
        """
    /// Window mode picker (settings) and the menu section of the mode items.
    static let windowSetting = "Finestra"
    static let fullOpacity = "Opacità piena"
    static let backgroundSetting = "Sfondo"
    static let opacitySetting = "Opacità"
    static let blurSetting = "Sfocatura"
    static let opacityFloorNote =
        "Senza sfocatura l'opacità resta almeno al \(PercentFormatter.whole(fraction: AppearanceDefaults.unblurredMinimumOpacity)), per leggibilità."
    static let animationSetting = "Animazioni"

    static func backgroundStyle(_ style: BackgroundStyle) -> String {
        switch style {
        case .solid: "Pieno"
        case .translucent: "Semitrasparente"
        }
    }

    /// `.window` keeps its saved raw value and is called "Standard".
    static func windowMode(_ mode: WindowMode) -> String {
        switch mode {
        case .edge: "Edge"
        case .window: "Standard"
        case .floating: "Flottante"
        }
    }

    static func showProvider(_ provider: Provider) -> String { "Mostra \(providerName(provider))" }

    static func animationStyle(_ style: AnimationStyle) -> String {
        switch style {
        case .live: "Vive"
        case .still: "Statiche"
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
        return [statusLine, "Ultimo aggiornamento \(updateTime(lastUpdate, now: now))"]
    }

    static func anthropicLimitsStatus(_ status: UsagePollStatus, now: Date) -> String {
        switch status {
        case .waiting: "Limiti Anthropic: in attesa…"
        case .updated(let date): "Limiti Anthropic: aggiornati \(updateTime(date, now: now))"
        case .tokenMissing: "Limiti Anthropic: token di Claude Code non trovato"
        case .tokenExpired: "Limiti Anthropic: token scaduto, avvia `claude` per rinnovarlo"
        case .refreshRejected: "Limiti Anthropic: accesso da rinnovare, esegui `claude` nel Terminale e accedi"
        case .tokenUnsaved: "Limiti Anthropic: token rinnovato ma non salvato, esegui `claude` nel Terminale e accedi"
        case .cannotSave: "Limiti Anthropic: impossibile salvare il token rinnovato nel portachiavi"
        case .unauthorized: "Limiti Anthropic: accesso rifiutato, avvia `claude` per rinnovare il login"
        case .unrecognized: "Limiti Anthropic: risposta non riconosciuta"
        case .offline: "Limiti Anthropic: rete non disponibile, riprovo"
        case .disabled: "Limiti Anthropic: disattivati"
        }
    }

    /// "alle 09:05", "ieri alle 23:59", "il 30/11 alle 14:07" (`UsageUpdateStampFormatter` decides the day).
    static func updateTime(_ date: Date, now: Date) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: date, now: now)
        switch stamp.day {
        case .today: return "alle \(stamp.time)"
        case .yesterday: return "ieri alle \(stamp.time)"
        case .date(let day): return "il \(day) alle \(stamp.time)"
        }
    }

    static func staleData(_ reason: String) -> String { "dati non aggiornati: \(reason)" }
    static func resetIn(_ duration: String) -> String { "reset tra \(duration)" }
}
