import Foundation
import DashboardCore

/// Every user-visible string of the dashboard (Italian UI).
enum Copy {
    static let sessionsTitle = "Sessioni"
    static let statsTitle = "Token ultimi \(AppConstants.statsDays) giorni"
    static let today = "Oggi"
    static let topProjects = "top"
    /// Marks an estimated value: "~42%" (spec §7b).
    static let approximatePrefix = "~"
    static let noSessions = "Nessuna sessione"
    static let idle = "ferma"
    static let readyAnswer = "risposta pronta"
    static let separator = " · "
    /// Between items laid out with their own spacing: "66% · RESET TRA 3G".
    static let middleDot = "·"
    /// Between a section title and its counts: "Sessioni // 2 aspettano te".
    static let labelSeparator = " // "

    // Console top bar
    /// Before each count: "◆ 3 AL LAVORO".
    static let countMarker = "◆"
    static let statistics = "Statistiche"
    /// Top bar, when the computer name cannot be read.
    static let unknownMac = "Mac"
    /// Accessibility label of the ⚙ button.
    static let settingsButton = "Impostazioni"
    /// Between the names of the providers with degraded data: "CLAUDE · CODEX DATI DATATI".
    static let providerListSeparator = " · "
    /// The top bar's degraded-data note.
    static func staleProviders(_ providers: [Provider]) -> String {
        "\(providers.map(providerName).joined(separator: providerListSeparator)) dati datati"
    }

    // Quota cards
    static let quotaZoneTitle = "Disponibilità"
    /// The cards show what is left of each window, explicitly labelled.
    static let remaining = "Residuo"
    /// A window without data: "—" where the value goes, "Non disponibile" where the reset goes.
    static let missingValue = "—"
    static let notAvailable = "Non disponibile"
    /// A window whose reset has passed: no percentage until a new reading arrives.
    static let awaitingUpdate = "in attesa di aggiornamento"
    static let divergentSources = "fonti divergenti"
    /// Source line of a provider with no reading at all.
    static let noReading = "nessuna lettura"
    /// Accessibility hint of a card's secondary row.
    static let switchWindowHint = "Mostra questa finestra nella ciambella"

    static func windowLabel(_ kind: LimitWindowKind) -> String {
        switch kind {
        case .fiveHour: "5h"
        case .weekly: "7g"
        }
    }

    /// Where the card's reading comes from (Global Constraints).
    static func quotaSource(_ source: QuotaSource) -> String {
        switch source {
        case .statusLine, .codexRollout: "rilevata dalle sessioni"
        case .anthropicAPI: "letta da Anthropic · endpoint non documentato"
        case .unknown: "origine non nota"
        }
    }

    /// The card of a provider that cannot be read yet (`IntegrationStatus.needsSetup`).
    static func needsSetup(_ provider: Provider) -> String {
        switch provider {
        case .claude: "Da configurare: installa la CLI claude"
        case .codex: "Da configurare: installa la CLI codex"
        case .antigravity: "Da configurare: installa la CLI agy"
        }
    }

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
        case .unauthorized: "Limiti Anthropic: accesso rifiutato, avvia `claude` per rinnovare il login"
        case .unrecognized: "Limiti Anthropic: risposta non riconosciuta"
        case .offline: "Limiti Anthropic: rete non disponibile, riprovo"
        case .disabled: "Limiti Anthropic: disattivati"
        }
    }

    /// "alle 09:05", "ieri alle 23:59", "il 30/11 alle 14:07" (`UsageUpdateStampFormatter` decides the day).
    private static func updateTime(_ date: Date, now: Date) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: date, now: now)
        switch stamp.day {
        case .today: return "alle \(stamp.time)"
        case .yesterday: return "ieri alle \(stamp.time)"
        case .date(let day): return "il \(day) alle \(stamp.time)"
        }
    }

    static func staleData(_ reason: String) -> String { "dati non aggiornati: \(reason)" }
    static func resetIn(_ duration: String) -> String { "reset tra \(duration)" }
    static func waitingCount(_ count: Int) -> String { count == 1 ? "1 aspetta te" : "\(count) aspettano te" }
    static func workingCount(_ count: Int) -> String { "\(count) al lavoro" }
    static func idleCount(_ count: Int) -> String { count == 1 ? "1 ferma" : "\(count) ferme" }
    static func waitingFor(_ duration: String) -> String { "da \(duration)" }
    static func moreSessions(_ count: Int) -> String { count == 1 ? "+1 altra" : "+\(count) altre" }

    static func waitReason(_ reason: WaitReason) -> String {
        switch reason {
        case .permission: "chiede permesso"
        case .question: "ha una domanda"
        case .sandbox: "chiede accesso sandbox"
        case .dialog: "ha un dialogo aperto"
        }
    }

    /// "chiede permesso: Bash npm test" — the reason, plus the last action when known.
    static func waitDetail(_ reason: WaitReason, lastAction: String?) -> String {
        guard let lastAction, reason == .permission else { return waitReason(reason) }
        return "\(waitReason(reason)): \(lastAction)"
    }
}
