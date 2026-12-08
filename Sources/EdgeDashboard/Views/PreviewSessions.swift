import Foundation
import DashboardCore

/// The sample sessions and the snapshots' actions (`PreviewData`).
extension PreviewData {
    /// Every session kind of the console: two requests (a permission with its command, a question first seen
    /// already waiting), a ready answer, two working sessions, and the inactive group's idle, ended and failed rows.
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
            claude("worker.zero-parser", .waiting(.permission, since: ago(6 * minute)), "Bash npm test",
                   pid: 4242, started: 48 * minute),
            claude("libro-prevenzione-bimbi", .waiting(.question, since: ago(4 * minute)), "Read capitolo-04.md",
                   pid: 4318, started: 2 * hour, observedOnly: true),
            claude("proqot.com", .ready(since: ago(2 * minute)), "Edit index.html", pid: 4377, started: 35 * minute),
            claude("tacticalwasp.com", .working(since: ago(minute)), "WebSearch", pid: 4401, started: 22 * minute,
                   name: "verifica SEO homepage"),
            codex("pdf-order-reader", .working(since: ago(3 * minute)), "running tests"),
            codex("radews.com", .idle(since: ago(hour + 5 * minute)), "Read README.md"),
            claude("edge-dashboard", .idle(since: ago(40 * minute)), "Edit TopBar.swift",
                   liveness: .noProcess(since: ago(40 * minute))),
            claude("nightly-report", .failed(since: ago(25 * minute)), nil, name: "report notturno"),
        ]
    }

    private static func codex(_ project: String, _ state: SessionState, _ action: String?) -> SessionSnapshot {
        SessionSnapshot(provider: .codex, sessionId: project, project: project, state: state, lastAction: action)
    }
}
