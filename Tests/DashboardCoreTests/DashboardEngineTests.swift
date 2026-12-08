import Foundation
import Testing
@testable import DashboardCore

/// Temporary sources and data directory for one engine, removed by `cleanUp()`.
private struct EngineSandbox {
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
        try DashboardEngine(paths: paths, store: UsageStore(inMemory: ()), calendar: Calendar(identifier: .gregorian))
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

@Suite struct DashboardEngineTests {
    @Test func refreshShowsRecentSessionsAndDropsHistoricalOnes() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        // A permission request never expires: without the history filter this two-day-old one would show.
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
