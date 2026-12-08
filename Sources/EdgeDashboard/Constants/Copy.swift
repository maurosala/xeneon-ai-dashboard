import Foundation
import DashboardCore

/// Every user-visible string of the dashboard (Italian UI).
enum Copy {
    static let limitsTitle = "Limiti abbonamento"
    static let sessionsTitle = "Sessioni"
    static let statsTitle = "Token ultimi \(AppConstants.statsDays) giorni"
    static let today = "Oggi"
    static let topProjects = "top:"
    static let fiveHourWindow = "5h"
    static let week = "settimana"
    static let unavailable = "n/d"
    static let approxZero = approximate(PercentFormatter.whole(0))
    static let resetDone = "reset avvenuto"
    static let noSessions = "Nessuna sessione"
    static let idle = "ferma"
    static let separator = " · "
    static let chartDayAxis = "Giorno"
    static let chartTokensAxis = "Token"

    // App shell
    static let appName = "Edge Agent Dashboard"
    static let firstImport = "Primo import dei log…"
    static let modeEdge = "Modalità: Edge a tutto schermo"
    static let modeWindow = "Modalità: Finestra"
    static let showWindow = "Mostra finestra"
    static let keepDisplaysAwake = "Schermi sempre accesi"
    static let refreshNow = "Aggiorna ora"
    static let quit = "Esci"
    static let anthropicLimitsToggle = "Leggi limiti da Anthropic"
    static let anthropicLimitsUnavailable = "Limiti Anthropic: non disponibili"

    static func providerName(_ provider: Provider) -> String {
        switch provider {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }

    static func anthropicLimitsUpdated(at date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = ShellSettings.updateTimeFormat
        return "Limiti Anthropic: aggiornati alle \(formatter.string(from: date))"
    }

    /// An estimated value, marked "~" (spec §7b).
    static func approximate(_ value: String) -> String { "~" + value }
    static func staleData(_ reason: String) -> String { "dati non aggiornati: \(reason)" }
    static func resetIn(_ duration: String) -> String { "reset tra \(duration)" }
    static func recentFiveHourTokens(_ tokens: String) -> String { "\(tokens) tok ultime 5h" }
    static func recentWeekTokens(_ tokens: String) -> String { "\(tokens) tok ultimi 7g" }
    static func waitingCount(_ count: Int) -> String { count == 1 ? "1 aspetta te" : "\(count) aspettano te" }
    static func workingCount(_ count: Int) -> String { "\(count) al lavoro" }
    static func idleCount(_ count: Int) -> String { count == 1 ? "1 ferma" : "\(count) ferme" }
    static func waitingFor(_ duration: String) -> String { "da \(duration)" }
    static func moreSessions(_ count: Int) -> String { count == 1 ? "+1 altra" : "+\(count) altre" }

    static func waitReason(_ reason: WaitReason) -> String {
        switch reason {
        case .permission: "chiede permesso"
        case .question: "ha una domanda"
        case .finished: "ha finito"
        }
    }

    /// "chiede permesso: Bash npm test" — the reason, plus the last action when known.
    static func waitDetail(_ reason: WaitReason, lastAction: String?) -> String {
        guard let lastAction, reason == .permission else { return waitReason(reason) }
        return "\(waitReason(reason)): \(lastAction)"
    }
}
