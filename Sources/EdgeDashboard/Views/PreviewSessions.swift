import Foundation
import DashboardCore

/// The sample sessions and the snapshots' actions (`PreviewData`).
extension PreviewData {
    /// Every session kind of the console: four requests (a permission with its command, a question first seen
    /// already waiting, a proposed plan, an Antigravity question), a ready answer, working sessions, and the inactive group's idle,
    /// ended and failed rows. Titles as the providers give them: a Codex thread name over its Codex Desktop folder, an
    /// Antigravity conversation title, and an untitled Antigravity conversation ("Conversation 8b9c0d").
    static let sessions = makeSessions(freshness: .fresh)
    /// `claude agents` timing out: the Claude sessions keep their last state, flagged stale.
    static let staleSessions = makeSessions(freshness: .stale(lastReceivedAt: ago(3 * minute)))
    /// The sample plus a Codex run that failed four minutes ago: the ERRORS group (`AppConstants.readyPriorityWindow`).
    static let alertSessions = sessions + [
        codex("ledger-sync", .failed(since: ago(4 * minute)), "Bash", name: "Sync the ledger exports"),
    ]
    /// A quiet Mac: the three Claude requests, the ready answer and one working session, so the Edge list leaves the
    /// Activity Stream room to open; the stream's other sessions are gone (inert rows, the list's fallback titles).
    static let quietSessions = Array(sessions.prefix(5))
    /// The MANUAL snapshot's last choice: after the two oldest requests, before the plan and the Antigravity question,
    /// which are therefore unseen (NEW).
    static let alertLastChoiceAt = ago(3 * minute + 30)
    /// What the MANUAL snapshot's user has seen: the requests on screen at `alertLastChoiceAt`.
    static var alertAttention: RequestAttention {
        var attention = RequestAttention(launchedAt: .distantPast)
        attention.userChose(seeing: alertSessions.filter { $0.state.since <= alertLastChoiceAt }, now: referenceDate)
        return attention
    }

    /// The permission request the detail follows; the question pinned by the detail-request snapshot.
    static let requestID = "claude:worker.zero-parser"
    static let questionID = "claude:libro-prevenzione-bimbi"
    /// The plan wait and the failed session the request-text snapshots pin.
    static let planID = "claude:xeneon-ai-dashboard"
    static let failureID = "claude:nightly-report"
    /// The working session the single-column detail snapshot shows.
    static let workingID = "claude:tacticalwasp.com"
    /// The ready answer and the recent Codex error (`alertSessions`) the detail snapshots pin.
    static let readyID = "claude:proqot.com"
    static let recentErrorID = "codex:ledger-sync"
    /// Today's tokens of two sessions ("SESSION TOKENS TODAY"); the others have none, so their detail shows no line.
    static let sessionTokensToday: [SessionSnapshot.ID: Int] = [workingID: 182_400, readyID: 640_000]
    /// The host app the snapshots offer for every live pid ("OPEN SESSION · Terminal").
    private static let hostName = "Terminal"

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
            claude("xeneon-ai-dashboard", .waiting(.plan, since: ago(3 * minute)), "Read", pid: 4365, started: 54 * minute),
            claude("proqot.com", .ready(since: ago(2 * minute)), "Edit", pid: 4377, started: 35 * minute),
            claude("tacticalwasp.com", .working(since: ago(minute)), "WebSearch", pid: 4401, started: 22 * minute,
                   name: "homepage SEO check"),
            antigravity("1c4e8b20-5d3f-4a6e-9b71-0e2f3a4b5c6d", .waiting(.question, since: ago(2 * minute)), "read_file",
                        title: "Data migration plan"),
            codex("fai-x20", .working(since: ago(3 * minute)), "Bash", name: "List the files in Downloads"),
            antigravity("7a2d9e04-3b1c-4f8a-a6d5-2c9e0f1b3a47", .working(since: ago(5 * minute)), "run_command",
                        title: "Search the Downloads files"),
            codex("radews.com", .idle(since: ago(hour + 5 * minute)), "apply_patch"),
            antigravity("9f3c2a71-0b4e-4d2a-8c1f-5e6d7a8b9c0d", .idle(since: ago(50 * minute)), "read_file", title: nil),
            claude("edge-dashboard", .idle(since: ago(40 * minute)), "Edit",
                   liveness: .noProcess(since: ago(40 * minute))),
            claude("nightly-report", .failed(since: ago(25 * minute)), nil, name: "nightly report"),
        ]
    }

    /// The Activity Stream of the sample, newest first: the requests, the ready answer and the working sessions as they
    /// arrived, tool changes (dimmed; the working Claude session's last five events fill its RECENT ACTIVITY), the
    /// rate-limit error, a session that ended, and the end of a session no longer listed (an inert row, titled by its
    /// project).
    static let activity: [ActivityEvent] = [
        event(.claude, "tacticalwasp.com", .toolChanged("WebSearch"), ago(20)),
        event(.claude, "tacticalwasp.com", .toolChanged("WebFetch"), ago(35)),
        event(.claude, "tacticalwasp.com", .toolChanged("Read"), ago(50)),
        event(.claude, "tacticalwasp.com", .startedWorking, ago(minute)),
        event(
            .antigravity, "1c4e8b20-5d3f-4a6e-9b71-0e2f3a4b5c6d", .needsAnswer(.question), ago(2 * minute), project: ""
        ),
        event(.claude, "proqot.com", .answerReady, ago(2 * minute + 10)),
        event(.codex, "fai-x20", .toolChanged("Bash"), ago(2 * minute + 40)),
        event(.claude, "xeneon-ai-dashboard", .needsApproval(.plan, tool: nil), ago(3 * minute)),
        event(.codex, "fai-x20", .startedWorking, ago(3 * minute + 5)),
        event(.claude, "libro-prevenzione-bimbi", .needsAnswer(.question), ago(4 * minute)),
        event(.antigravity, "7a2d9e04-3b1c-4f8a-a6d5-2c9e0f1b3a47", .startedWorking, ago(5 * minute), project: ""),
        event(.claude, "worker.zero-parser", .needsApproval(.permission, tool: "Bash"), ago(6 * minute)),
        event(.claude, "worker.zero-parser", .toolChanged("Read"), ago(6 * minute + 30)),
        event(.claude, "tacticalwasp.com", .answerReady, ago(9 * minute)),
        event(.claude, "nightly-report", .failed(.rateLimit), ago(25 * minute)),
        event(.claude, "edge-dashboard", .ended, ago(40 * minute)),
        event(.codex, "invoice-cleanup", .ended, ago(52 * minute)),
    ]

    /// The stream of `alertSessions`: the sample's, with the Codex run failing (no category: Codex gives none).
    static let alertActivity = (activity + [event(.codex, "ledger-sync", .failed(nil), ago(4 * minute))])
        .sorted { $0.at > $1.at }

    /// What the Claude relay sent for the sample sessions (memory only in the app): the permission's `npm test`, two
    /// questions (one with several answers allowed), a plan longer than `Theme.Detail.planLines`, and the
    /// `rate_limit` error of the failed session.
    static let requests: [SessionSnapshot.ID: RequestText] = {
        let texts = [
            RequestText(
                provider: .claude, sessionId: "worker.zero-parser", observedAt: ago(6 * minute), kind: .permission,
                toolName: ClaudeHookKeys.bashTool, text: "npm test"
            ),
            RequestText(
                provider: .claude, sessionId: "libro-prevenzione-bimbi", observedAt: ago(4 * minute), kind: .question,
                toolName: ClaudeHookKeys.askUserQuestion, questions: [
                    RequestQuestion(
                        header: "Layout", question: "Which format do we use for the printed book?",
                        options: ["A5 (Recommended)", "17×24 cm", "Square 21×21 cm"], multiSelect: false
                    ),
                    RequestQuestion(
                        header: "Chapters", question: "Which chapters do we review before printing?",
                        options: ["Safe sleep", "Nutrition", "First aid"], multiSelect: true
                    ),
                ]
            ),
            RequestText(
                provider: .claude, sessionId: "xeneon-ai-dashboard", observedAt: ago(3 * minute), kind: .plan,
                toolName: ClaudeHookKeys.exitPlanMode, text: samplePlan
            ),
            RequestText(
                provider: .claude, sessionId: "nightly-report", observedAt: ago(25 * minute), kind: .failure,
                text: "429 Too Many Requests", failure: .rateLimit
            ),
        ]
        return Dictionary(uniqueKeysWithValues: texts.map { ($0.sessionKey, $0) })
    }()

    /// Twelve lines: the detail shows ten and cuts the rest.
    private static let samplePlan = """
        ## Plan: Claude requests in the detail
        1. Start the socket listener when the app launches
        2. Make the data folder private before the bind
        3. Pass the request text to both details
        4. Show questions and options, plan and command
        5. Show the category of API errors
        6. Stop the listener on quit
        7. Add the previews of the four cases
        8. Update Capabilities, Known limits and Privacy
        9. Check the previews at 2560×720 and 1280×360
        10. Run swift build and swift test
        11. Review with Mauro
        """

    /// A hook event of the sample; the project is the session id unless given (Antigravity sends none).
    private static func event(
        _ provider: Provider, _ sessionId: String, _ kind: ActivityKind, _ at: Date, project: String? = nil
    ) -> ActivityEvent {
        ActivityEvent(
            at: at, provider: provider, sessionKey: "\(provider.rawValue):\(sessionId)", project: project ?? sessionId,
            kind: kind, source: .hooks
        )
    }

    private static func codex(_ project: String, _ state: SessionState, _ action: String?, name: String? = nil) -> SessionSnapshot {
        SessionSnapshot(provider: .codex, sessionId: project, project: project, state: state, lastAction: action, name: name)
    }

    /// Antigravity sends no folder: the title is the conversation's, or the short fallback.
    private static func antigravity(_ id: String, _ state: SessionState, _ action: String?, title: String?) -> SessionSnapshot {
        SessionSnapshot(provider: .antigravity, sessionId: id, project: "", state: state, lastAction: action, name: title)
    }
}
