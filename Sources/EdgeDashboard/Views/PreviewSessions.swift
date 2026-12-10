import Foundation
import DashboardCore

/// The sample sessions and the snapshots' actions (`PreviewData`).
extension PreviewData {
    /// Every session kind of the console: three requests (a permission with its command, a question first seen
    /// already waiting, an Antigravity question), a ready answer, working sessions, and the inactive group's idle,
    /// ended and failed rows. Titles as the providers give them: a Codex thread name over its Codex Desktop folder, an
    /// Antigravity conversation title, and an untitled Antigravity conversation ("Conversazione 8b9c0d").
    static let sessions = makeSessions(freshness: .fresh)
    /// `claude agents` timing out: the Claude sessions keep their last state, flagged stale.
    static let staleSessions = makeSessions(freshness: .stale(lastReceivedAt: ago(3 * minute)))

    /// The permission request the detail follows; the question pinned by the detail-request snapshot.
    static let requestID = "claude:worker.zero-parser"
    static let questionID = "claude:libro-prevenzione-bimbi"
    /// The working session the single-column detail snapshot shows.
    static let workingID = "claude:tacticalwasp.com"
    /// The host app the snapshots offer for every live pid ("Apri nell'app · Terminale").
    private static let hostName = "Terminale"

    /// The snapshots show Standard; their controls do nothing.
    static let actions: ConsoleActions = {
        var actions = ConsoleActions(
            showStatistics: {}, showSettings: { _ in }, selectLimit: { _, _ in }, windowMode: .fixed(.window)
        )
        actions.hostApplication = { _ in HostApplication(name: hostName) {} }
        return actions
    }()

    private static func makeSessions(freshness claudeFreshness: SessionFreshness) -> [SessionSnapshot] {
        func claude(
            _ project: String, _ state: SessionState, _ action: String?, pid: Int32? = nil, started: TimeInterval = 0,
            liveness: Liveness? = nil, name: String? = nil, observedOnly: Bool = false
        ) -> SessionSnapshot {
            SessionSnapshot(
                provider: .claude, sessionId: project, project: project, state: state, lastAction: action,
                liveness: liveness ?? pid.map { .processAlive(pid: $0, startedAt: ago(started)) } ?? .unknown,
                freshness: claudeFreshness, name: name, cwd: "~/dev/\(project)", waitObservedOnly: observedOnly, pid: pid
            )
        }
        return [
            claude("worker.zero-parser", .waiting(.permission, since: ago(6 * minute)), "Bash",
                   pid: 4242, started: 48 * minute),
            claude("libro-prevenzione-bimbi", .waiting(.question, since: ago(4 * minute)), "Read",
                   pid: 4318, started: 2 * hour, observedOnly: true),
            claude("proqot.com", .ready(since: ago(2 * minute)), "Edit", pid: 4377, started: 35 * minute),
            claude("tacticalwasp.com", .working(since: ago(minute)), "WebSearch", pid: 4401, started: 22 * minute,
                   name: "verifica SEO homepage"),
            antigravity("1c4e8b20-5d3f-4a6e-9b71-0e2f3a4b5c6d", .waiting(.question, since: ago(2 * minute)), "read_file",
                        title: "Piano di migrazione dati"),
            codex("fai-x20", .working(since: ago(3 * minute)), "Bash", name: "Elenca i file in Downloads"),
            antigravity("7a2d9e04-3b1c-4f8a-a6d5-2c9e0f1b3a47", .working(since: ago(5 * minute)), "run_command",
                        title: "Ricerca sui file di Downloads"),
            codex("radews.com", .idle(since: ago(hour + 5 * minute)), "apply_patch"),
            antigravity("9f3c2a71-0b4e-4d2a-8c1f-5e6d7a8b9c0d", .idle(since: ago(50 * minute)), "read_file", title: nil),
            claude("edge-dashboard", .idle(since: ago(40 * minute)), "Edit",
                   liveness: .noProcess(since: ago(40 * minute))),
            claude("nightly-report", .failed(since: ago(25 * minute)), nil, name: "report notturno"),
        ]
    }

    private static func codex(_ project: String, _ state: SessionState, _ action: String?, name: String? = nil) -> SessionSnapshot {
        SessionSnapshot(provider: .codex, sessionId: project, project: project, state: state, lastAction: action, name: name)
    }

    /// Antigravity sends no folder: the title is the conversation's, or the short fallback.
    private static func antigravity(_ id: String, _ state: SessionState, _ action: String?, title: String?) -> SessionSnapshot {
        SessionSnapshot(provider: .antigravity, sessionId: id, project: "", state: state, lastAction: action, name: title)
    }
}
