import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Temporary sources and data directory for one engine, removed by `cleanUp()`.
struct EngineSandbox {
    let root: URL
    let paths: SourcePaths

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("engine-\(UUID().uuidString)", isDirectory: true)
        paths = SourcePaths(
            claudeProjects: root.appendingPathComponent("claude/projects", isDirectory: true),
            codexSessions: root.appendingPathComponent("codex/sessions", isDirectory: true),
            dataDir: root.appendingPathComponent("data", isDirectory: true),
            claudeSettings: root.appendingPathComponent("settings.json")
        )
    }

    func makeEngine() throws -> DashboardEngine {
        try makeEngine(store: UsageStore(inMemory: ()))
    }

    func makeEngine(store: UsageStore, log: @escaping @Sendable (String) -> Void = { _ in }) -> DashboardEngine {
        DashboardEngine(paths: paths, store: store, calendar: Calendar(identifier: .gregorian), log: log)
    }

    func appendHookEvents(_ lines: [String]) throws {
        try FileManager.default.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
        let url = paths.hookEvents
        if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(lines.map { $0 + "\n" }.joined().utf8))
    }

    /// A transcript the current user cannot read.
    func writeUnreadableTranscript() throws -> URL {
        let url = paths.claudeProjects.appendingPathComponent("-Users-me-dev-x/s.jsonl")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        return url
    }

    func makeReadable(_ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    }

    func writeTranscript(_ lines: [String], session: String, subagent: String? = nil) throws {
        var url = paths.claudeProjects.appendingPathComponent("-Users-me-dev-\(session)", isDirectory: true)
        url = subagent.map { url.appendingPathComponent("\(session)/subagents/agent-\($0).jsonl") }
            ?? url.appendingPathComponent("\(session).jsonl")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: url)
    }

    func savedSessionState() throws -> String {
        String(decoding: try Data(contentsOf: paths.sessionState), as: UTF8.self)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}

private let now = Date(timeIntervalSince1970: 1_796_715_700)

private func hookLine(_ event: String, session: String, at date: Date, extra: String = "") -> String {
    #"{"ts":\#(date.timeIntervalSince1970),"event":"\#(event)","payload":{"session_id":"\#(session)","cwd":"/Users/me/dev/\#(session)","hook_event_name":"\#(event)"\#(extra)}}"#
}

private func permissionLine(session: String, at date: Date) -> String {
    hookLine("Notification", session: session, at: date, extra: #","message":"Claude needs your permission to use Bash""#)
}

private func toolUseLine(session: String, at date: Date, tool: String, sidechain: Bool = false) -> String {
    let timestamp = ISO8601DateFormatter().string(from: date)
    return #"{"type":"assistant","isSidechain":\#(sidechain),"timestamp":"\#(timestamp)","sessionId":"\#(session)","cwd":"/Users/me/dev/\#(session)","message":{"id":"m-\#(UUID().uuidString)","content":[{"type":"tool_use","id":"t","name":"\#(tool)","input":{}}],"usage":{"input_tokens":1,"output_tokens":1}}}"#
}

private func subagentHookLine(_ event: String, session: String, agent: String, at date: Date, extra: String = "") -> String {
    hookLine(event, session: session, at: date, extra: #","agent_id":"\#(agent)""# + extra)
}

private func codexHookLine(_ event: String, at date: Date, extra: String = "") -> String {
    #"{"ts":\#(date.timeIntervalSince1970),"event":"\#(event)","provider":"codex","payload":{"session_id":"\#(codexSessionId)","cwd":"/Users/mock/Documents/Codex/mock-project","hook_event_name":"\#(event)"\#(extra)}}"#
}

@Suite struct DashboardEngineTests {
    /// A pass reports whether a Claude turn ended (`Stop`, `StopFailure`), so the Anthropic quota is asked again.
    /// Codex turns and subagents do not count.
    @Test func ingestReportsAClaudeTurnThatEnded() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "s1", at: now)])
        #expect(await engine.ingest(now: now.addingTimeInterval(1)) == false)
        try box.appendHookEvents([hookLine("Stop", session: "s1", at: now.addingTimeInterval(10))])
        #expect(await engine.ingest(now: now.addingTimeInterval(11)) == true)
        try box.appendHookEvents([codexHookLine("Stop", at: now.addingTimeInterval(20))])
        #expect(await engine.ingest(now: now.addingTimeInterval(21)) == false)
        try box.appendHookEvents([subagentHookLine("Stop", session: "s1", agent: "a1", at: now.addingTimeInterval(30))])
        #expect(await engine.ingest(now: now.addingTimeInterval(31)) == false)
        try box.appendHookEvents([hookLine("StopFailure", session: "s1", at: now.addingTimeInterval(40))])
        #expect(await engine.ingest(now: now.addingTimeInterval(41)) == true)
    }

    @Test func codexHookAndRolloutMergeIntoOneSession() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let rollout = box.paths.codexSessions.appendingPathComponent("2026/12/08/rollout-x.jsonl")
        try FileManager.default.createDirectory(at: rollout.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(try fixtureData("codex-rollout")).write(to: rollout)
        // The rollout turn starts at 2026-12-08T07:41:41Z; the hook line comes right after it.
        let rolloutStart = Date(timeIntervalSince1970: 1_796_715_701.75)
        try box.appendHookEvents([codexHookLine("PreToolUse", at: rolloutStart.addingTimeInterval(2), extra: #","tool_name":"Bash""#)])
        let engine = try box.makeEngine()

        let state = try await engine.refresh(now: rolloutStart.addingTimeInterval(3))
        #expect(state.sessions.map(\.id) == ["codex:\(codexSessionId)"])
        #expect(state.sessions.first?.lastAction == "Bash")
    }

    /// Claude Code 2.1.339 live: the generic `permission_prompt` ~6 s after the request must not turn a question or
    /// a plan into "asks permission" in the Detail.
    @Test func genericPermissionPromptKeepsTheQuestionAndPlanReasons() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let generic = #","notification_type":"permission_prompt","message":"Claude needs your permission""#
        let planPrompt = #","notification_type":"permission_prompt","message":"Claude Code needs your approval for the plan""#
        let tool = { (name: String) in #","tool_name":"\#(name)""# }
        try box.appendHookEvents([
            hookLine("PreToolUse", session: "q", at: now, extra: tool("AskUserQuestion")),
            hookLine("PermissionRequest", session: "q", at: now.addingTimeInterval(0.0002), extra: tool("AskUserQuestion")),
            hookLine("Notification", session: "q", at: now.addingTimeInterval(6), extra: generic),
            hookLine("PreToolUse", session: "p", at: now, extra: tool("ExitPlanMode")),
            hookLine("PermissionRequest", session: "p", at: now.addingTimeInterval(0.0002), extra: tool("ExitPlanMode")),
            hookLine("Notification", session: "p", at: now.addingTimeInterval(6), extra: planPrompt),
        ])
        let state = try await box.makeEngine().refresh(now: now.addingTimeInterval(8))
        let byId = Dictionary(uniqueKeysWithValues: state.sessions.map { ($0.id, $0.state) })
        #expect(byId["claude:q"] == .waiting(.question, since: now))
        #expect(byId["claude:p"] == .waiting(.plan, since: now))
    }

    @Test func rolloutHeartbeatsDoNotEndACodexPermissionWait() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let rollout = box.paths.codexSessions.appendingPathComponent("2026/12/08/rollout-x.jsonl")
        try FileManager.default.createDirectory(at: rollout.deletingLastPathComponent(), withIntermediateDirectories: true)
        try box.appendHookEvents([])
        // Task started at 07:41:41.753Z, token_count heartbeats at :47.465Z and :48.100Z.
        let taskStart = Date(timeIntervalSince1970: 1_796_715_701.753)
        let permissionAt = taskStart.addingTimeInterval(1)   // before the first heartbeat
        let lines = try fixtureLines("codex-rollout").prefix(4)
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: rollout)
        try box.appendHookEvents([codexHookLine("PermissionRequest", at: permissionAt)])
        let engine = try box.makeEngine()

        let waiting = try await engine.refresh(now: taskStart.addingTimeInterval(20))
        #expect(waiting.sessions.map(\.state) == [.waiting(.permission, since: permissionAt)])

        // The approved tool ran: working again.
        try box.appendHookEvents([codexHookLine("PostToolUse", at: taskStart.addingTimeInterval(10), extra: #","tool_name":"Bash""#)])
        let working = try await engine.refresh(now: taskStart.addingTimeInterval(20))
        #expect(working.sessions.map(\.state) == [.working(since: taskStart.addingTimeInterval(10))])
    }

    @Test func storeLimitsShowsOfficialPercentImmediately() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let resetsAt = now.addingTimeInterval(3600)
        let limits = ProviderLimits(
            provider: .claude, fiveHour: LimitWindow(usedPercent: 18, windowMinutes: 300, resetsAt: resetsAt),
            weekly: nil, observedAt: now
        )

        let state = try await engine.storeLimits(limits, now: now)
        #expect(state.limits[.claude]?.fiveHour == .official(18, resetsAt: resetsAt))
    }

    @Test func officialReadingsBecomeBurn() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let first = now.addingTimeInterval(-600)
        let resetsAt = now.addingTimeInterval(3600)
        func reading(_ percent: Double, at date: Date) -> ProviderLimits {
            ProviderLimits(
                provider: .claude, fiveHour: LimitWindow(usedPercent: percent, windowMinutes: 300, resetsAt: resetsAt),
                weekly: nil, observedAt: date
            )
        }

        _ = try await engine.storeLimits(reading(10, at: first), now: first)
        let state = try await engine.storeLimits(reading(20, at: now), now: now)

        #expect(state.burn[.claude]?[.fiveHour]?.current != nil)
        #expect(state.burn[.claude]?[.weekly]?.current == nil)
    }

    @Test func estimatedReadingAddsNoSample() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let store = try UsageStore(inMemory: ())
        let engine = box.makeEngine(store: store)
        let observed = now.addingTimeInterval(-AppConstants.staleLimitsAge - 60)
        let limits = ProviderLimits(
            provider: .claude, fiveHour: LimitWindow(usedPercent: 30, windowMinutes: 300, resetsAt: now.addingTimeInterval(3600)),
            weekly: nil, observedAt: observed
        )

        let state = try await engine.storeLimits(limits, now: now)

        #expect(state.limits[.claude]?.fiveHour == .estimated(30, resetsAt: now.addingTimeInterval(3600)))
        #expect(state.burn[.claude]?[.fiveHour]?.current == nil)
        #expect(try store.quotaSamples(since: .distantPast).isEmpty)
    }

    @Test func storedSamplesLoadAtOpenAndFeedBurn() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let store = try UsageStore(inMemory: ())
        let resetsAt = now.addingTimeInterval(3600)
        try store.insertQuotaSample(
            QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 10, observedAt: now.addingTimeInterval(-600)),
            pruningBefore: .distantPast
        )
        let engine = box.makeEngine(store: store)
        let limits = ProviderLimits(
            provider: .claude, fiveHour: LimitWindow(usedPercent: 20, windowMinutes: 300, resetsAt: resetsAt),
            weekly: nil, observedAt: now
        )

        let state = try await engine.storeLimits(limits, now: now)

        #expect(state.burn[.claude]?[.fiveHour]?.current != nil)
    }

    @Test func apiReadingWinsOverOlderStatusLineFile() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let resetsAt = now.addingTimeInterval(3600)
        let api = ProviderLimits(
            provider: .claude, fiveHour: LimitWindow(usedPercent: 18, windowMinutes: 300, resetsAt: resetsAt),
            weekly: nil, observedAt: now
        )
        _ = try await engine.storeLimits(api, now: now)

        try FileManager.default.createDirectory(at: box.paths.dataDir, withIntermediateDirectories: true)
        let older = Int(now.timeIntervalSince1970) - 600
        try Data("""
        {"observed_at":\(older),"rate_limits":{"five_hour":{"used_percentage":50,"resets_at":\(Int(resetsAt.timeIntervalSince1970))}}}
        """.utf8).write(to: box.paths.claudeLimits)

        let state = try await engine.refresh(now: now)
        #expect(state.limits[.claude]?.fiveHour == .official(18, resetsAt: resetsAt))
    }

    @Test func subagentActivityNeverEndsAPermissionWait() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let start = now.addingTimeInterval(-120)
        // Main session: a tool, then a permission request. Two subagents keep working in parallel.
        try box.appendHookEvents([
            hookLine("PreToolUse", session: "main", at: start, extra: #","tool_name":"Bash""#),
            permissionLine(session: "main", at: start.addingTimeInterval(1)),
            subagentHookLine("PreToolUse", session: "main", agent: "a1", at: start.addingTimeInterval(2), extra: #","tool_name":"Read""#),
            subagentHookLine("PreToolUse", session: "main", agent: "a2", at: start.addingTimeInterval(3), extra: #","tool_name":"Grep""#),
            subagentHookLine("UserPromptSubmit", session: "main", agent: "a2", at: start.addingTimeInterval(4)),
        ])
        try box.writeTranscript([toolUseLine(session: "main", at: start.addingTimeInterval(5), tool: "Glob", sidechain: true)], session: "main")
        try box.writeTranscript([toolUseLine(session: "main", at: start.addingTimeInterval(6), tool: "Read")], session: "main", subagent: "a1")
        try box.writeTranscript([toolUseLine(session: "main", at: start.addingTimeInterval(7), tool: "Grep")], session: "main", subagent: "a2")
        let engine = try box.makeEngine()

        let waiting = try await engine.refresh(now: now)
        #expect(waiting.sessions.map(\.state) == [.waiting(.permission, since: start.addingTimeInterval(1))])
        #expect(waiting.sessions.first?.lastAction == "Bash")

        // The main session moves on: the wait ends.
        try box.appendHookEvents([hookLine("PreToolUse", session: "main", at: start.addingTimeInterval(8), extra: #","tool_name":"Bash""#)])
        let working = try await engine.refresh(now: now)
        #expect(working.sessions.map(\.state) == [.working(since: start.addingTimeInterval(8))])
    }

    @Test func sessionFileIsSavedOnlyWhenTheStateChanges() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "busy", at: now)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)
        #expect(FileManager.default.fileExists(atPath: box.paths.sessionState.path))

        try FileManager.default.removeItem(at: box.paths.sessionState)
        _ = try await engine.refresh(now: now.addingTimeInterval(5))
        _ = try await engine.rebuild(now: now.addingTimeInterval(10))
        #expect(!FileManager.default.fileExists(atPath: box.paths.sessionState.path))

        try box.appendHookEvents([hookLine("Stop", session: "busy", at: now.addingTimeInterval(20))])
        _ = try await engine.refresh(now: now.addingTimeInterval(20))
        #expect(FileManager.default.fileExists(atPath: box.paths.sessionState.path))
    }

    @Test func savedSessionsArePrunedOnceTheyNoLongerShow() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([
            hookLine("Stop", session: "old-session", at: now),
            permissionLine(session: "blocked-session", at: now),
        ])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)
        #expect(try box.savedSessionState().contains("old-session"))

        let later = now.addingTimeInterval(AppConstants.recentSessionWindow + 1)
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "new-session", at: later)])
        let state = try await engine.refresh(now: later)

        #expect(state.sessions.map(\.sessionId) == ["new-session"])
        let saved = try box.savedSessionState()
        #expect(!saved.contains("old-session") && !saved.contains("blocked-session"))
    }

    @Test func tickKeepsCachedStatisticsUntilARefreshStoresNewRows() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.writeTranscript([toolUseLine(session: "p", at: now.addingTimeInterval(-60), tool: "Bash")], session: "p")
        let engine = try box.makeEngine()
        #expect(try await engine.refresh(now: now).todayTotal == 2)

        try box.writeTranscript([
            toolUseLine(session: "p", at: now.addingTimeInterval(-60), tool: "Bash"),
            toolUseLine(session: "p", at: now.addingTimeInterval(-30), tool: "Edit"),
        ], session: "p")
        #expect(try await engine.rebuild(now: now.addingTimeInterval(5)).todayTotal == 2)
        #expect(try await engine.refresh(now: now.addingTimeInterval(5)).todayTotal == 4)
    }

    @Test func refreshShowsRecentSessionsAndDropsHistoricalOnes() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        // Without the history filter this two-day-old permission request would be replayed into the state.
        try box.appendHookEvents([
            permissionLine(session: "ancient", at: now.addingTimeInterval(-2 * AppConstants.recentSessionWindow)),
            permissionLine(session: "fresh", at: now.addingTimeInterval(-60)),
        ])
        let engine = try box.makeEngine()

        let state = try await engine.refresh(now: now)

        #expect(state.sessions.map(\.sessionId) == ["fresh"])
        #expect(state.waitingCount == 1)
        #expect(state.ingestionError == nil)
    }

    @Test func rebuildRecomputesExpiryWithoutIngesting() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "busy", at: now)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let later = now.addingTimeInterval(AppConstants.workingIdleExpiry + 1)
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "unseen", at: later)])
        let rebuilt = try await engine.rebuild(now: later)

        #expect(rebuilt.sessions.map(\.sessionId) == ["busy"])
        #expect(rebuilt.sessions.first.map { if case .idle = $0.state { true } else { false } } == true)

        let refreshed = try await engine.refresh(now: later)
        #expect(Set(refreshed.sessions.map(\.sessionId)) == ["busy", "unseen"])
    }

    @Test func ingestionFailureIsReportedAndKeptUntilARefreshSucceeds() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let transcript = try box.writeUnreadableTranscript()
        let engine = try box.makeEngine()

        let failed = try await engine.refresh(now: now)
        let error = try #require(failed.ingestionError)
        #expect(error.contains(transcript.lastPathComponent))

        #expect(try await engine.rebuild(now: now).ingestionError == error)

        try box.makeReadable(transcript)
        #expect(try await engine.refresh(now: now).ingestionError == nil)
    }

    @Test func partialFailureStillShowsOtherSources() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        _ = try box.writeUnreadableTranscript()
        try box.appendHookEvents([permissionLine(session: "fresh", at: now)])
        let engine = try box.makeEngine()

        let state = try await engine.refresh(now: now)

        #expect(state.sessions.map(\.sessionId) == ["fresh"])
        #expect(state.ingestionError != nil)
    }

    @Test func waitingSessionSurvivesARestartWithoutNewEvents() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let store = try UsageStore(inMemory: ())
        try box.appendHookEvents([permissionLine(session: "blocked", at: now.addingTimeInterval(-600))])
        _ = try await box.makeEngine(store: store).refresh(now: now)
        #expect(FileManager.default.fileExists(atPath: box.paths.sessionState.path))

        // A new engine over the same data dir and store: the hook log has nothing new to read.
        let restarted = box.makeEngine(store: store)
        let state = try await restarted.refresh(now: now.addingTimeInterval(60))

        #expect(state.sessions.map(\.sessionId) == ["blocked"])
        #expect(state.sessions.first?.state == .waiting(.permission, since: now.addingTimeInterval(-600)))
    }

    @Test func corruptSessionFileGivesAnEmptyMachine() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try FileManager.default.createDirectory(at: box.paths.dataDir, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: box.paths.sessionState)
        let messages = Mutex<[String]>([])

        let engine = box.makeEngine(store: try UsageStore(inMemory: ())) { message in messages.withLock { $0.append(message) } }
        let state = try await engine.refresh(now: now)

        #expect(state.sessions.isEmpty)
        #expect(messages.withLock { $0.count } == 1)
    }

    @Test func missingSessionFileIsAQuietFirstRun() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let messages = Mutex<[String]>([])

        let engine = box.makeEngine(store: try UsageStore(inMemory: ())) { message in messages.withLock { $0.append(message) } }

        #expect(try await engine.refresh(now: now).sessions.isEmpty)
        #expect(messages.withLock { $0.isEmpty })
    }

    @Test func severalErrorsAreSummarizedWithACount() {
        #expect(DashboardEngine.summary(of: []) == nil)
        #expect(DashboardEngine.summary(of: ["a: boom"]) == "a: boom")
        #expect(DashboardEngine.summary(of: ["a: boom", "b: bang", "c: pow"]) == "a: boom (+2)")
    }

    @Test func summaryShowsOnlyTheFileName() {
        #expect(DashboardEngine.summary(of: ["/Users/me/.claude/projects/x/s.jsonl: boom"]) == "s.jsonl: boom")
        #expect(DashboardEngine.summary(of: ["no path here"]) == "no path here")
    }

    @Test func systemErrorsAreDescribedShortly() {
        let denied = CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: "/tmp/x.jsonl"])
        let text = ErrorText.short(denied)
        #expect(!text.contains("Error Domain"))
        #expect(text == (denied as NSError).localizedDescription)
        #expect(ErrorText.short(IngestionError.nothingReadable(errors: ["a"])) == IngestionError.nothingReadable(errors: ["a"]).description)
    }
}

private func agent(_ sessionId: String, _ status: ClaudeAgentStatus, waitingFor: ClaudeAgentWaitingFor? = nil,
                   cwd: String = "/Users/example/elsewhere") -> ClaudeAgentEntry {
    ClaudeAgentEntry(
        pid: 321, cwd: cwd, kind: "interactive", startedAt: now.addingTimeInterval(-3600),
        sessionId: sessionId, name: "named-\(sessionId)", status: status, waitingFor: waitingFor
    )
}

private struct AgentsReadFailure: Error {}

@Suite struct DashboardEngineAgentsTests {
    @Test func agentsWinOnStateAndHooksLendLastActionAndProject() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([hookLine("PreToolUse", session: "s1", at: now.addingTimeInterval(-30), extra: #","tool_name":"Bash""#)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let state = try await engine.applyClaudeAgents(.success([agent("s1", .idle)]), now: now)

        #expect(state.sessions.count == 1)
        let session = try #require(state.sessions.first)
        #expect(session.state == .idle(since: now))
        #expect(session.liveness == .processAlive(pid: 321, startedAt: now.addingTimeInterval(-3600)))
        #expect(session.lastAction == "Bash")
        #expect(session.project == "s1")
        #expect(session.name == "named-s1")
        #expect(session.cwd == "/Users/example/elsewhere")
        #expect(session.pid == 321)
    }

    @Test func hookOnlySessionsKeepTheirHookState() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([permissionLine(session: "hooked", at: now.addingTimeInterval(-60))])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let state = try await engine.applyClaudeAgents(.success([agent("listed", .busy)]), now: now)

        let hooked = try #require(state.sessions.first { $0.sessionId == "hooked" })
        #expect(hooked.state == .waiting(.permission, since: now.addingTimeInterval(-60)))
        #expect(hooked.liveness == .unknown)
        let listed = try #require(state.sessions.first { $0.sessionId == "listed" })
        #expect(listed.project == "elsewhere")
        #expect(state.waitingCount == 1)
        #expect(state.workingCount == 1)
    }

    @Test func hookSeenWaitLendsItsStartToTheSameAgentsWait() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([permissionLine(session: "s1", at: now.addingTimeInterval(-600))])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let state = try await engine.applyClaudeAgents(
            .success([agent("s1", .waiting, waitingFor: .permissionPrompt)]), now: now
        )

        let session = try #require(state.sessions.first)
        #expect(session.state == .waiting(.permission, since: now.addingTimeInterval(-600)))
        #expect(!session.waitObservedOnly)
    }

    @Test func failedReadKeepsTheListStaleAndReportsATransientError() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let ok = try await engine.applyClaudeAgents(.success([agent("s1", .busy)]), now: now)
        #expect(ok.integrations[.claude] == .ready)

        let failed = try await engine.applyClaudeAgents(.failure(AgentsReadFailure()), now: now.addingTimeInterval(2))

        #expect(failed.sessions.map(\.sessionId) == ["s1"])
        #expect(failed.sessions.first?.freshness == .stale(lastReceivedAt: now))
        guard case .transientError(let text)? = failed.integrations[.claude] else {
            Issue.record("expected a transient error, got \(String(describing: failed.integrations[.claude]))")
            return
        }
        #expect(!text.isEmpty)
    }

    @Test func missingBinaryKeepsTheListStaleAndReportsNotInstalled() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        _ = try await engine.applyClaudeAgents(.read(.success([agent("s1", .busy)])), now: now)

        let missing = try await engine.applyClaudeAgents(.binaryMissing, now: now.addingTimeInterval(2))

        #expect(missing.sessions.map(\.sessionId) == ["s1"])
        #expect(missing.sessions.first?.freshness == .stale(lastReceivedAt: now))
        #expect(missing.integrations[.claude] == .notInstalled)

        let back = try await engine.applyClaudeAgents(.read(.success([agent("s1", .busy)])), now: now.addingTimeInterval(4))
        #expect(back.integrations[.claude] == .ready)
        #expect(back.sessions.first?.freshness == .fresh)
    }

    @Test func missingBinaryPastRetentionEmptiesTheViewAndItsFile() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let store = try UsageStore(inMemory: ())
        let engine = box.makeEngine(store: store)
        _ = try await engine.applyClaudeAgents(.read(.success([agent("s1", .waiting, waitingFor: .permissionPrompt)])), now: now)
        _ = try await engine.applyClaudeAgents(.binaryMissing, now: now.addingTimeInterval(2))

        let expired = try await engine.applyClaudeAgents(
            .binaryMissing, now: now.addingTimeInterval(AppConstants.deadSessionRetention)
        )

        #expect(expired.sessions.isEmpty)
        #expect(expired.waitingCount == 0)
        let restarted = try await box.makeEngine(store: store).rebuild(now: now.addingTimeInterval(2))
        #expect(restarted.sessions.isEmpty)
    }

    @Test func laterHookToolEventWinsOverAStaleAgentsWait() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let bash = #","tool_name":"Bash""#
        try box.appendHookEvents([hookLine("PreToolUse", session: "s1", at: now.addingTimeInterval(-30), extra: bash)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now.addingTimeInterval(-29))
        _ = try await engine.applyClaudeAgents(.success([agent("s1", .waiting, waitingFor: .permissionPrompt)]), now: now)
        _ = try await engine.applyClaudeAgents(.failure(AgentsReadFailure()), now: now.addingTimeInterval(2))
        try box.appendHookEvents([hookLine("PreToolUse", session: "s1", at: now.addingTimeInterval(5), extra: bash)])

        let state = try await engine.refresh(now: now.addingTimeInterval(6))

        let session = try #require(state.sessions.first)
        #expect(session.state == .working(since: now.addingTimeInterval(-30)))
        #expect(session.freshness == .fresh)
        #expect(state.waitingCount == 0)
        #expect(state.workingCount == 1)
    }

    @Test func laterSessionEndShowsAStaleAgentsWaitAsEnded() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        _ = try await engine.applyClaudeAgents(.success([agent("s1", .waiting, waitingFor: .permissionPrompt)]), now: now)
        _ = try await engine.applyClaudeAgents(.failure(AgentsReadFailure()), now: now.addingTimeInterval(2))
        try box.appendHookEvents([hookLine("SessionEnd", session: "s1", at: now.addingTimeInterval(5))])

        let state = try await engine.refresh(now: now.addingTimeInterval(6))

        let session = try #require(state.sessions.first)
        #expect(session.state == .idle(since: now.addingTimeInterval(5)))
        #expect(session.liveness == .noProcess(since: now.addingTimeInterval(5)))
        #expect(state.waitingCount == 0)
        #expect(state.workingCount == 0)
        #expect(SessionGroups.make(state.sessions, now: now).inactive.map(\.sessionId) == ["s1"])
    }

    @Test func agentsReadsAreShownWhileAnIngestionPassRuns() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([permissionLine(session: "hooked", at: now.addingTimeInterval(-60))])
        let started = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let passReleased = Mutex(false)
        // An archive from an earlier run: its figures show during the pass.
        let store = try UsageStore(inMemory: ())
        try store.insert([UsageRecord(
            id: "earlier", provider: .claude, sessionId: "old", project: "p", timestamp: now.addingTimeInterval(-120),
            tokens: TokenUsage(output: 42)
        )])
        let engine = DashboardEngine(
            paths: box.paths, store: store, calendar: Calendar(identifier: .gregorian),
            log: { _ in }, willRunPass: {
                started.signal()
                release.wait()
                passReleased.withLock { $0 = true }
            }
        )
        // Releases the pass anyway, so a regression fails instead of hanging.
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { release.signal() }
        let refresh = Task { try await engine.refresh(now: now) }
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                started.wait()
                continuation.resume()
            }
        }

        let during = try await engine.applyClaudeAgents(.success([agent("s1", .busy)]), now: now)

        #expect(!passReleased.withLock { $0 })
        #expect(during.sessions.map(\.sessionId) == ["s1"])
        #expect(during.daily.count == AppConstants.statsDays)
        #expect(during.todayTotal == 42)
        release.signal()
        let after = try await refresh.value
        #expect(Set(after.sessions.map(\.sessionId)) == ["s1", "hooked"])
        #expect(after.daily.count == AppConstants.statsDays)
    }

    @Test func integrationDefaultsAndOverrides() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()

        let initial = try await engine.rebuild(now: now)
        // Ruling R4 (extended to Antigravity, T3-a): no Codex or Antigravity status before its service reports.
        #expect(initial.integrations[.codex] == nil)
        #expect(initial.integrations[.antigravity] == nil)
        #expect(initial.quotaProviders.contains(.antigravity))
        #expect(initial.quotaProviders.contains(.codex))
        #expect(initial.integrations[.claude] == .ready)

        await engine.setIntegrationStatus(.notInstalled, for: .claude)
        let codexLimits = ProviderLimits(
            provider: .codex, fiveHour: LimitWindow(usedPercent: 10, windowMinutes: 300, resetsAt: now.addingTimeInterval(600)),
            weekly: nil, observedAt: now
        )
        let updated = try await engine.storeLimits(codexLimits, now: now)
        #expect(updated.integrations[.claude] == .notInstalled)
        #expect(updated.integrations[.codex] == .ready)
    }

    @Test func applyCodexQuotaStoresReadingAndStatus() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let reading = ProviderLimits(
            provider: .codex, fiveHour: LimitWindow(usedPercent: 10, windowMinutes: 300, resetsAt: now.addingTimeInterval(600)),
            weekly: nil, observedAt: now, source: .codexAppServer
        )

        let state = try await engine.applyCodexQuota(.limits(reading), now: now)
        #expect(state.limits[.codex]?.source == .codexAppServer)
        #expect(state.limits[.codex]?.fiveHour == .official(10, resetsAt: now.addingTimeInterval(600)))
        #expect(state.integrations[.codex] == .ready)

        // A failure keeps the last reading and reports the error; a signed-out account asks to sign in.
        let failed = try await engine.applyCodexQuota(.failure(.timedOut), now: now.addingTimeInterval(60))
        #expect(failed.limits[.codex]?.source == .codexAppServer)
        #expect(failed.integrations[.codex] == .transientError(CodexAppServerError.timedOut.description))
        let signedOut = try await engine.applyCodexQuota(.account(.signedOut), now: now.addingTimeInterval(120))
        #expect(signedOut.integrations[.codex] == .loginRequired)
    }

    @Test func applyAntigravityQuotaStoresReadingAndStatus() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let reading = ProviderLimits(
            provider: .antigravity, fiveHour: nil,
            weekly: LimitWindow(usedPercent: 40, windowMinutes: 10_080, resetsAt: now.addingTimeInterval(600)),
            observedAt: now, source: .antigravityCLI
        )

        let state = try await engine.applyAntigravityQuota(.limits(reading), now: now)
        #expect(state.limits[.antigravity]?.source == .antigravityCLI)
        #expect(state.limits[.antigravity]?.weekly == .official(40, resetsAt: now.addingTimeInterval(600)))
        #expect(state.integrations[.antigravity] == .ready)

        // Anything else stores nothing: the reading stays, the status follows the outcome.
        let failed = try await engine.applyAntigravityQuota(.failure(.timedOut), now: now.addingTimeInterval(60))
        #expect(failed.limits[.antigravity]?.source == .antigravityCLI)
        #expect(failed.integrations[.antigravity] == .transientError(AntigravityCLIError.timedOut.description))
        let flooded = try await engine.applyAntigravityQuota(.failure(.outputTooLarge), now: now.addingTimeInterval(90))
        #expect(flooded.limits[.antigravity]?.weekly == .official(40, resetsAt: now.addingTimeInterval(600)))
        let outdated = try await engine.applyAntigravityQuota(.outdated("agy 1.5.21"), now: now.addingTimeInterval(120))
        #expect(outdated.integrations[.antigravity] == .unsupportedVersion)
        let missing = try await engine.applyAntigravityQuota(.binaryMissing, now: now.addingTimeInterval(180))
        #expect(missing.integrations[.antigravity] == .notInstalled)
    }

    /// Ruling R4: before the first Codex outcome the card has no status line; the first outcome sets it.
    @Test func codexHasNoCardStatusBeforeTheFirstOutcome() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()

        let initial = try await engine.rebuild(now: now)
        #expect(initial.integrations[.codex].flatMap(QuotaCardStatus.make) == nil)
        #expect(initial.limits[.codex]?.hasReading == false)

        let missing = try await engine.applyCodexQuota(.binaryMissing, now: now)
        #expect(missing.integrations[.codex].flatMap(QuotaCardStatus.make) == .notInstalled)
    }

    /// Ruling R4 extended to Antigravity (T3-a): no "Da configurare" while the first `agy` read runs; a reading saved
    /// by an earlier run shows at launch (`.ready`, never replaced by a status line); the first outcome sets the status.
    @Test func antigravityHasNoCardStatusBeforeTheFirstOutcome() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let initial = try await box.makeEngine().rebuild(now: now)
        #expect(initial.integrations[.antigravity].flatMap(QuotaCardStatus.make) == nil)

        let store = try UsageStore(inMemory: ())
        try store.saveReading(ProviderLimits(
            provider: .antigravity, fiveHour: nil,
            weekly: LimitWindow(usedPercent: 100, windowMinutes: 10_080, resetsAt: now.addingTimeInterval(600)),
            observedAt: now.addingTimeInterval(-120), source: .antigravityCLI
        ))
        let engine = box.makeEngine(store: store)
        let launched = try await engine.rebuild(now: now)
        #expect(launched.integrations[.antigravity] == .ready)
        let display = try #require(launched.limits[.antigravity])
        #expect(QuotaCardStatus.showsReadout(integration: launched.integrations[.antigravity], hasReading: display.hasReading))

        let missing = try await engine.applyAntigravityQuota(.binaryMissing, now: now)
        #expect(missing.integrations[.antigravity].flatMap(QuotaCardStatus.make) == .notInstalled)
    }

    @Test func agentsViewSurvivesARestart() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let store = try UsageStore(inMemory: ())
        _ = try await box.makeEngine(store: store).applyClaudeAgents(
            .success([agent("s1", .waiting, waitingFor: .inputNeeded)]), now: now
        )
        #expect(FileManager.default.fileExists(atPath: box.paths.claudeAgentsState.path))

        let restarted = box.makeEngine(store: store)
        let state = try await restarted.rebuild(now: now.addingTimeInterval(60))

        let session = try #require(state.sessions.first)
        #expect(session.sessionId == "s1")
        #expect(session.state == .waiting(.question, since: now))
        #expect(session.waitObservedOnly)
        #expect(session.liveness == .processAlive(pid: 321, startedAt: now.addingTimeInterval(-3600)))

        let failed = try await restarted.applyClaudeAgents(.failure(AgentsReadFailure()), now: now.addingTimeInterval(62))
        #expect(failed.sessions.first?.freshness == .stale(lastReceivedAt: now))
    }

    @Test func corruptAgentsFileStartsEmptyAndIsLogged() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try FileManager.default.createDirectory(at: box.paths.dataDir, withIntermediateDirectories: true)
        try Data("{ nope".utf8).write(to: box.paths.claudeAgentsState)
        let messages = Mutex<[String]>([])

        let engine = box.makeEngine(store: try UsageStore(inMemory: ())) { message in messages.withLock { $0.append(message) } }

        #expect(try await engine.rebuild(now: now).sessions.isEmpty)
        #expect(messages.withLock { $0.count } == 1)
    }

    @Test func readyAgentsSessionBecomesIdleAfterTheExpiry() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let done = ClaudeAgentEntry(cwd: "/tmp/bg", kind: "background", state: .done, id: "bg")
        _ = try await engine.applyClaudeAgents(.success([done]), now: now)

        let later = try await engine.rebuild(now: now.addingTimeInterval(AppConstants.finishedWaitExpiry))

        #expect(later.sessions.first?.state == .idle(since: now.addingTimeInterval(AppConstants.finishedWaitExpiry)))
    }
}

private func requestText(
    _ kind: RequestText.Kind, session: String, at date: Date, questions: [RequestQuestion] = [], text: String? = nil,
    failure: StopFailureKind? = nil
) -> RequestText {
    RequestText(
        provider: .claude, sessionId: session, observedAt: date, kind: kind, questions: questions, text: text, failure: failure
    )
}

private let twoQuestions = [
    RequestQuestion(header: "Database", question: "Which database?", options: ["PostgreSQL", "SQLite"], multiSelect: false),
    RequestQuestion(header: "Extras", question: "Which extras?", options: ["Metrics", "Tracing"], multiSelect: true),
]

private func askLine(_ event: String, session: String, at date: Date) -> String {
    hookLine(event, session: session, at: date, extra: #","tool_name":"AskUserQuestion""#)
}

@Suite struct DashboardEngineRequestTextTests {
    @Test func questionTextShowsWhileWaitingThenClears() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let asked = now.addingTimeInterval(-30)
        try box.appendHookEvents([askLine("PreToolUse", session: "s1", at: asked)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let shown = try await engine.applyRequestText(requestText(.question, session: "s1", at: asked, questions: twoQuestions), now: now)

        #expect(shown.sessions.first?.state == .waiting(.question, since: asked))
        #expect(shown.requests["claude:s1"]?.questions.count == 2)

        try box.appendHookEvents([askLine("PostToolUse", session: "s1", at: now.addingTimeInterval(-10))])
        let answered = try await engine.refresh(now: now)
        #expect(answered.requests.isEmpty)
    }

    @Test func textArrivingBeforeItsLineShowsOnceWaiting() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let asked = now.addingTimeInterval(-30)
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let early = try await engine.applyRequestText(requestText(.question, session: "s1", at: asked, questions: twoQuestions), now: now)
        #expect(early.requests.isEmpty)

        try box.appendHookEvents([askLine("PreToolUse", session: "s1", at: asked)])
        let state = try await engine.refresh(now: now)
        #expect(state.requests["claude:s1"]?.questions.count == 2)
    }

    @Test func agentsListedSessionShowsHookText() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("listed", .waiting, waitingFor: .permissionPrompt)]), now: now)

        let state = try await engine.applyRequestText(
            requestText(.permission, session: "listed", at: now.addingTimeInterval(-5), text: "swift build"), now: now
        )

        #expect(state.sessions.first?.state.isWaiting == true)
        #expect(state.requests["claude:listed"]?.text == "swift build")
    }

    @Test func failedSessionShowsFailure() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let failedAt = now.addingTimeInterval(-20)
        try box.appendHookEvents([hookLine("StopFailure", session: "s1", at: failedAt)])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)

        let state = try await engine.applyRequestText(
            requestText(.failure, session: "s1", at: failedAt, text: "429 Too Many Requests", failure: .rateLimit), now: now
        )

        #expect(state.sessions.first?.state == .failed(since: failedAt))
        #expect(state.requests["claude:s1"]?.failure == .rateLimit)
    }

    /// Claude's async `PreToolUse` and `PermissionRequest` may be stamped in either order: the pair still shows a
    /// permission wait with its command, until a later start of the tool.
    @Test(arguments: [true, false])
    func permissionPairShowsItsCommandInEitherOrder(inverted: Bool) async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let started = now.addingTimeInterval(-10)
        let requested = started.addingTimeInterval(inverted ? -0.2 : 0.2)
        let bash = #","tool_name":"Bash""#
        let engine = try box.makeEngine()
        // The tool start is read in one pass, the permission line in the next (the arrival order of two relays).
        try box.appendHookEvents([hookLine("PreToolUse", session: "s1", at: started, extra: bash)])
        _ = try await engine.refresh(now: now)
        let command = RequestText(provider: .claude, sessionId: "s1", observedAt: requested, kind: .permission,
                                  toolName: "Bash", text: "swift build")
        _ = try await engine.applyRequestText(command, now: now)
        try box.appendHookEvents([hookLine("PermissionRequest", session: "s1", at: requested, extra: bash)])

        let waiting = try await engine.refresh(now: now)

        #expect(waiting.sessions.first?.state == .waiting(.permission, since: requested))
        #expect(waiting.requests["claude:s1"]?.text == "swift build")

        try box.appendHookEvents([hookLine("PreToolUse", session: "s1", at: started.addingTimeInterval(5), extra: bash)])
        let resumed = try await engine.refresh(now: now)
        #expect(resumed.sessions.first?.state == .working(since: started.addingTimeInterval(5)))
        #expect(resumed.requests.isEmpty)
    }

    /// Both lines in one pass (sorted by time): the inverted pair still waits.
    @Test func invertedPermissionPairInOnePassWaits() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let started = now.addingTimeInterval(-10)
        let requested = started.addingTimeInterval(-0.2)
        let bash = #","tool_name":"Bash""#
        try box.appendHookEvents([
            hookLine("PreToolUse", session: "s1", at: started, extra: bash),
            hookLine("PermissionRequest", session: "s1", at: requested, extra: bash),
        ])
        let engine = try box.makeEngine()
        _ = try await engine.applyRequestText(
            RequestText(provider: .claude, sessionId: "s1", observedAt: requested, kind: .permission, toolName: "Bash",
                        text: "swift build"), now: now)

        let state = try await engine.refresh(now: now)

        #expect(state.sessions.first?.state == .waiting(.permission, since: requested))
        #expect(state.requests["claude:s1"]?.text == "swift build")
    }

    @Test func requestTextIsNeverSaved() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let marker = "SECRET-MARKER-\(UUID().uuidString)"
        let asked = now.addingTimeInterval(-30)
        try box.appendHookEvents([
            askLine("PreToolUse", session: "s1", at: asked),
            hookLine("StopFailure", session: "s2", at: asked),
        ])
        // An unreadable saved state makes the engine log a line, so the capture below is known to work.
        try Data("not json".utf8).write(to: box.paths.sessionState)
        let logged = Mutex<[String]>([])
        let engine = DashboardEngine(
            paths: box.paths, store: try UsageStore(databaseURL: box.paths.database),
            calendar: Calendar(identifier: .gregorian), log: { line in logged.withLock { $0.append(line) } }
        )
        let loud = [RequestQuestion(header: marker, question: marker, options: [marker, marker], multiSelect: true)]
        _ = try await engine.refresh(now: now)
        _ = try await engine.applyRequestText(requestText(.question, session: "s1", at: asked, questions: loud, text: marker), now: now)
        _ = try await engine.applyRequestText(requestText(.failure, session: "s2", at: asked, text: marker, failure: .serverError), now: now)
        _ = try await engine.applyRequestText(requestText(.permission, session: "listed", at: asked, text: marker), now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("listed", .waiting, waitingFor: .permissionPrompt)]), now: now)
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "s3", at: now.addingTimeInterval(-5))])
        let state = try await engine.refresh(now: now)
        #expect(state.requests.count == 3)

        var scanned = 0
        for subpath in try FileManager.default.subpathsOfDirectory(atPath: box.root.path) {
            let url = box.root.appendingPathComponent(subpath)
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true { continue }
            scanned += 1
            #expect(!(try Data(contentsOf: url)).contains(Data(marker.utf8)), "\(url.lastPathComponent) holds request text")
        }
        #expect(scanned >= 3)
        #expect(FileManager.default.fileExists(atPath: box.paths.sessionState.path))
        #expect(FileManager.default.fileExists(atPath: box.paths.claudeAgentsState.path))

        let lines = logged.withLock { $0 }
        #expect(!lines.isEmpty)
        #expect(lines.allSatisfy { !$0.contains(marker) }, "the engine log holds request text")
    }
}

@Suite struct DashboardEngineActivityTests {
    @Test func ingestFeedsActivity() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s1", at: now.addingTimeInterval(-30)),
            hookLine("PreToolUse", session: "s1", at: now.addingTimeInterval(-20), extra: #","tool_name":"Bash""#),
            permissionLine(session: "s1", at: now.addingTimeInterval(-10)),
        ])
        let engine = try box.makeEngine()

        // The first pass and the launch replay read the same lines: each transition is logged once.
        var state = try await engine.refresh(now: now)
        #expect(state.activity.map(\.kind) == [.needsApproval(.permission, tool: "Bash"), .toolChanged("Bash"), .startedWorking])
        #expect(state.activity.map(\.at) == [-10, -20, -30].map { now.addingTimeInterval($0) })
        #expect(state.activity.allSatisfy { $0.source == .hooks && $0.sessionKey == "claude:s1" && $0.project == "s1" })

        try box.appendHookEvents([hookLine("Stop", session: "s1", at: now.addingTimeInterval(5))])
        state = try await engine.refresh(now: now.addingTimeInterval(6))
        #expect(state.activity.map(\.kind).first == .answerReady)
        #expect(state.activity.count == 4)
        // A rebuild records nothing new.
        #expect(try await engine.rebuild(now: now.addingTimeInterval(7)).activity == state.activity)
    }

    /// A Claude `PermissionRequest` for Bash puts the tool on the approval line.
    @Test func permissionRequestNamesTheToolInActivity() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let bash = #","tool_name":"Bash""#
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s1", at: now.addingTimeInterval(-30)),
            hookLine("PermissionRequest", session: "s1", at: now.addingTimeInterval(-10), extra: bash),
        ])
        let engine = try box.makeEngine()

        let state = try await engine.refresh(now: now)
        #expect(state.activity.map(\.kind).first == .needsApproval(.permission, tool: "Bash"))
        #expect(state.activity.filter { $0.kind.identity == .needsApproval(.permission, tool: nil) }.count == 1)
    }

    @Test func claudeAgentsChangeFeedsActivityOnce() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()

        var state = try await engine.applyClaudeAgents(.success([agent("solo", .busy)]), now: now)
        #expect(state.activity.isEmpty)   // first sight: no history for an agents-only session
        let waiting = [agent("solo", .waiting, waitingFor: .permissionPrompt)]
        state = try await engine.applyClaudeAgents(.success(waiting), now: now.addingTimeInterval(2))
        state = try await engine.applyClaudeAgents(.success(waiting), now: now.addingTimeInterval(4))
        state = try await engine.rebuild(now: now.addingTimeInterval(5))

        let event = try #require(state.activity.first)
        #expect(state.activity.count == 1)
        #expect(event.kind == .needsApproval(.permission, tool: nil))
        #expect(event.source == .claudeAgents)
        #expect(event.at == now.addingTimeInterval(2))
        #expect(event.sessionKey == "claude:solo")
    }

    /// The socket text of a failure arrives before the first pass, which reads the `StopFailure` line that the launch
    /// replay reads too: one event, with the failure's category.
    @Test func failureReadByFirstPassAndReplayLoggedOnceWithItsKind() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let failedAt = now.addingTimeInterval(-20)
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s2", at: failedAt.addingTimeInterval(-5)),
            hookLine("StopFailure", session: "s2", at: failedAt),
        ])
        let engine = try box.makeEngine()
        _ = try await engine.applyRequestText(requestText(.failure, session: "s2", at: failedAt, failure: .serverError), now: now)

        let state = try await engine.refresh(now: now)

        #expect(state.activity.map(\.kind) == [.failed(.serverError), .startedWorking])
        #expect(state.activity.map(\.at) == [failedAt, failedAt.addingTimeInterval(-5)])
    }

    /// A session the hooks know logs nothing from `claude agents`, except its process going away: one `ended`.
    @Test func agentsDepartureOfHookSessionLogsEndedOnce() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s1", at: now.addingTimeInterval(-30)),
            hookLine("Stop", session: "s1", at: now.addingTimeInterval(-20)),
        ])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("s1", .idle)]), now: now.addingTimeInterval(1))
        _ = try await engine.applyClaudeAgents(.success([]), now: now.addingTimeInterval(2))
        let state = try await engine.applyClaudeAgents(.success([]), now: now.addingTimeInterval(4))

        #expect(state.activity.map(\.kind) == [.ended, .answerReady, .startedWorking])
        let ended = try #require(state.activity.first)
        #expect(ended.source == .claudeAgents)
        #expect(ended.at == now.addingTimeInterval(2))
    }

    /// A session only `claude agents` knows logs `ended` when its process goes away, at that time, once.
    @Test func agentsOnlyDepartureLogsEndedOnce() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        _ = try await engine.applyClaudeAgents(.success([agent("solo", .busy)]), now: now)
        _ = try await engine.applyClaudeAgents(.success([]), now: now.addingTimeInterval(2))
        _ = try await engine.applyClaudeAgents(.success([]), now: now.addingTimeInterval(4))
        let state = try await engine.rebuild(now: now.addingTimeInterval(5))

        #expect(state.activity.map(\.kind) == [.ended])
        let ended = try #require(state.activity.first)
        #expect(ended.source == .claudeAgents)
        #expect(ended.sessionKey == "claude:solo")
        #expect(ended.at == now.addingTimeInterval(2))
    }

    /// A session the hooks saw end is not ended again, nor turned idle, by `claude agents` seeing its process go.
    @Test func hookEndedSessionNotEndedAgainByAgents() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([hookLine("UserPromptSubmit", session: "s1", at: now.addingTimeInterval(-30))])
        let engine = try box.makeEngine()
        _ = try await engine.refresh(now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("s1", .busy)]), now: now.addingTimeInterval(1))
        try box.appendHookEvents([hookLine("SessionEnd", session: "s1", at: now.addingTimeInterval(2))])
        _ = try await engine.refresh(now: now.addingTimeInterval(3))
        let state = try await engine.applyClaudeAgents(.success([]), now: now.addingTimeInterval(4))

        #expect(state.activity.map(\.kind) == [.ended, .startedWorking])
        #expect(state.activity.allSatisfy { $0.source == .hooks })
    }

    /// A hook log the replay cannot read is reported once, with no text from it.
    @Test func unreadableHookLogLoggedOnce() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try FileManager.default.createDirectory(at: box.paths.hookEvents, withIntermediateDirectories: true)
        let logged = Mutex<[String]>([])
        let engine = box.makeEngine(store: try UsageStore(inMemory: ()), log: { line in logged.withLock { $0.append(line) } })

        _ = try await engine.refresh(now: now)
        _ = try await engine.refresh(now: now.addingTimeInterval(1))

        #expect(logged.withLock { $0 }.filter { $0 == EngineLogCopy.activityReplayUnreadable }.count == 1)
    }

    /// Review Focus 3: a hidden provider's events stay in memory but are not shown.
    @Test func hiddenProviderActivityProjected() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s1", at: now.addingTimeInterval(-20)),
            codexHookLine("UserPromptSubmit", at: now.addingTimeInterval(-10)),
        ])
        let state = try await box.makeEngine().refresh(now: now)
        #expect(Set(state.activity.map(\.provider)) == [.claude, .codex])

        #expect(VisibleProjection.project(state, visible: [.claude]).activity.map(\.provider) == [.claude])
        #expect(VisibleProjection.project(state, visible: [.codex]).activity.map(\.provider) == [.codex])
        #expect(VisibleProjection.project(state, visible: []).activity.isEmpty)
    }

    /// The activity log lives in memory only: no new file, and request texts reach neither a file nor the log.
    @Test func activityNeverSaved() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let marker = "SECRET-MARKER-\(UUID().uuidString)"
        let asked = now.addingTimeInterval(-30)
        try box.appendHookEvents([
            hookLine("UserPromptSubmit", session: "s1", at: asked.addingTimeInterval(-5)),
            askLine("PreToolUse", session: "s1", at: asked),
            hookLine("StopFailure", session: "s2", at: asked),
        ])
        try Data("not json".utf8).write(to: box.paths.sessionState)
        let logged = Mutex<[String]>([])
        let engine = DashboardEngine(
            paths: box.paths, store: try UsageStore(databaseURL: box.paths.database),
            calendar: Calendar(identifier: .gregorian), log: { line in logged.withLock { $0.append(line) } }
        )
        _ = try await engine.applyRequestText(requestText(.question, session: "s1", at: asked, text: marker), now: now)
        _ = try await engine.applyRequestText(requestText(.failure, session: "s2", at: asked, text: marker, failure: .serverError), now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("listed", .busy)]), now: now)
        _ = try await engine.applyClaudeAgents(.success([agent("listed", .idle)]), now: now.addingTimeInterval(1))
        let state = try await engine.refresh(now: now.addingTimeInterval(2))
        #expect(state.activity.contains { $0.source == .hooks })
        #expect(state.activity.contains { $0.source == .claudeAgents })

        // The database may come with its `-wal` / `-shm` companions.
        let known = Set([box.paths.hookEvents, box.paths.sessionState, box.paths.claudeAgentsState, box.paths.database]
            .map(\.lastPathComponent))
        for subpath in try FileManager.default.subpathsOfDirectory(atPath: box.root.path) {
            let url = box.root.appendingPathComponent(subpath)
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true { continue }
            let name = url.lastPathComponent
            #expect(known.contains { name.hasPrefix($0) }, "\(name) is a new file")
            #expect(!(try Data(contentsOf: url)).contains(Data(marker.utf8)), "\(name) holds request text")
        }
        let lines = logged.withLock { $0 }
        #expect(!lines.isEmpty)
        #expect(lines.allSatisfy { !$0.contains(marker) }, "the engine log holds request text")
    }
}
