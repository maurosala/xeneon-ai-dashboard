import Foundation
import DashboardCore

/// The console's words (Italian UI): top bar, quota cards, sessions zone and detail panel. Split from `Copy` like
/// `ThemeConsole` from `Theme`.
extension Copy {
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
    /// A window that has not started (Antigravity sends a reset at the Unix epoch): where the reset goes.
    static let notYetUsed = "non ancora usata"
    static let divergentSources = "fonti divergenti"
    /// Status line of a provider with no reading at all.
    static let noReading = "nessuna lettura"
    /// Accessibility hint of a card's ⇄ button (its label is the other window's, "7g").
    static let switchWindowHint = "Mostra questa finestra nella ciambella"
    /// Accessibility hint of a card while its provider filters the session list.
    static let showAllSessionsHint = "Mostra tutte le sessioni"
    /// Accessibility hint of a card: tapping it filters the session list to its provider.
    static func showOnlySessionsHint(_ provider: Provider) -> String {
        "Mostra solo le sessioni di \(providerName(provider))"
    }

    static func windowLabel(_ kind: LimitWindowKind) -> String {
        switch kind {
        case .fiveHour: "5h"
        case .weekly: "7g"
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

    /// The line of a card whose provider gives no reading (`QuotaCardStatus`, Global Constraints). Antigravity names
    /// its CLI: its quotas come only from `agy`.
    static func quotaStatus(_ status: QuotaCardStatus, provider: Provider) -> String {
        switch (status, provider) {
        case (.needsSetup, _): needsSetup(provider)
        case (.notInstalled, .antigravity): "CLI agy non trovata"
        case (.notInstalled, _): "\(providerName(provider)) non trovato"
        case (.loginRequired, _): "Accedi a \(providerName(provider)) per leggere le quote"
        case (.unsupportedVersion, .antigravity): "Aggiorna agy alla \(AntigravityCLIKeys.minimumVersion) o successiva"
        case (.unsupportedVersion, _): "Versione di \(providerName(provider)) non supportata"
        case (.quotaNotApplicable, _): "Account API: nessuna quota di abbonamento"
        }
    }

    static func waitingCount(_ count: Int) -> String { count == 1 ? "1 aspetta te" : "\(count) aspettano te" }
    static func workingCount(_ count: Int) -> String { "\(count) al lavoro" }

    // Sessions zone
    static let sessionsZoneTitle = "Sessioni di questo Mac"
    static let noSessions = "Nessuna sessione"
    /// The list filtered to a provider that has no session: "Nessuna sessione Codex".
    static func noProviderSessions(_ provider: Provider) -> String { "\(noSessions) \(providerName(provider))" }
    /// The sessions header's tag while a quota card filters the list: "SOLO CLAUDE" (a tap clears it).
    static func onlyProvider(_ provider: Provider) -> String { "Solo \(providerName(provider))" }
    static let processEnded = "processo terminato"
    /// Tag of a row whose source stopped answering (its state is the last one read).
    static let staleSession = "dati datati"
    /// Disclosure marks of the inactive group: collapsed, expanded.
    static let groupCollapsed = "▸"
    static let groupExpanded = "▾"

    static func inactiveGroup(_ count: Int) -> String { "Inattive e concluse (\(count))" }

    /// The state of a session, always written out (Global Constraints).
    static func sessionState(_ kind: SessionStatusKind) -> String {
        switch kind {
        case .working: "Al lavoro"
        case .awaitingAnswer: "Attende risposta"
        case .awaitingApproval: "Attende autorizzazione"
        case .ready: "Risposta pronta"
        case .idle: "Inattiva"
        case .failed: "Errore"
        case .unknown: "Stato non aggiornato"
        }
    }

    /// "da 6m"; "rilevata in attesa da 6m" when the wait was already under way when first seen.
    static func timeInState(_ time: TimeInState) -> String {
        switch time {
        case .inState(let elapsed): "da \(elapsed)"
        case .observedWaiting(let elapsed): "rilevata in attesa da \(elapsed)"
        }
    }

    /// Counts in the zone header and beside the inactive group (Ruling R3).
    static func sessionCount(_ count: SessionCount) -> String {
        let value = count.value
        return switch count.kind {
        case .waiting: waitingCount(value)
        case .ready: value == 1 ? "1 pronta" : "\(value) pronte"
        case .working: workingCount(value)
        case .failed: value == 1 ? "1 errore" : "\(value) errori"
        case .unknown: value == 1 ? "1 non aggiornata" : "\(value) non aggiornate"
        }
    }

    // Detail panel
    static let detailTitle = "Dettaglio"
    static let following = "In evidenza: segue la richiesta più urgente"
    static let followAutomatically = "Mostra la più urgente"
    static let closeDetail = "Chiudi"
    /// Back from the full-height detail of the single-column layout.
    static let backToSessions = "Sessioni"
    static let openInApp = "Apri nell'app"
    /// A request whose text or command the source did not give.
    static let contentInSourceApp = "Il contenuto è disponibile nell'app di origine"
    static let noProviders = "Nessun provider selezionato"
    static let openSettings = "Apri impostazioni"
    static let factReason = "Motivo"
    /// The tool a permission request is about.
    static let factTool = "Strumento"
    // Request text (Claude hooks, memory only)
    static let factQuestion = "Domanda"
    static let factOptions = "Opzioni"
    static let multipleAnswers = "Più risposte possibili"
    static let factPlan = "Piano proposto"
    /// The summary of a `Bash` permission (its command line).
    static let factCommand = "Comando"
    /// The summary of any other tool's permission (a file, a path, an address…).
    static let factRequest = "Richiesta"
    static let factMessage = "Messaggio"
    static let factError = "Errore"
    static let factLastAction = "Ultima attività"
    static let factFolder = "Cartella"
    static let factProcess = "Processo"
    static let factName = "Nome"

    /// "pid 4242 · avviato alle 14:58".
    static func process(pid: Int32, startedAt: Date?, now: Date) -> String {
        let pidText = "pid \(pid)"
        guard let startedAt else { return pidText }
        return "\(pidText)\(separator)avviato \(updateTime(startedAt, now: now))"
    }

    /// "Domanda · Database": the question's header, when it has one, in its label.
    static func questionLabel(header: String?) -> String {
        guard let header, !header.isEmpty else { return factQuestion }
        return "\(factQuestion)\(separator)\(header)"
    }

    /// "Opzioni · Più risposte possibili" when more than one option may be chosen.
    static func optionsLabel(multiSelect: Bool) -> String {
        multiSelect ? "\(factOptions)\(separator)\(multipleAnswers)" : factOptions
    }

    /// One option of a question: "· Italiano".
    static func option(_ label: String) -> String { "\(middleDot) \(label)" }

    /// The label of a permission's summary: "Comando" for `Bash`, "Richiesta" for every other tool.
    static func requestSummaryLabel(tool: String?) -> String {
        tool == ClaudeHookKeys.bashTool ? factCommand : factRequest
    }

    /// The category of the API error that ended a Claude turn (`StopFailure`, Global Constraints).
    static func stopFailure(_ kind: StopFailureKind) -> String {
        switch kind {
        case .rateLimit: "Limite di utilizzo raggiunto"
        case .authenticationFailed: "Autenticazione non riuscita"
        case .oauthOrgNotAllowed: "Organizzazione non autorizzata"
        case .accountOnHold: "Account sospeso"
        case .billingError: "Problema di fatturazione"
        case .invalidRequest: "Richiesta non valida"
        case .modelNotFound: "Modello non trovato"
        case .serverError: "Errore del server"
        case .maxOutputTokens: "Risposta troppo lunga"
        case .cloudCredentialError: "Credenziali cloud non valide"
        case .unknown: "Errore sconosciuto"
        }
    }

    static func waitReason(_ reason: WaitReason) -> String {
        switch reason {
        case .permission: "chiede permesso"
        case .question: "ha una domanda"
        case .sandbox: "chiede accesso sandbox"
        case .dialog: "ha un dialogo aperto"
        case .plan: "propone un piano"
        }
    }
}
