import Foundation
import Testing
@testable import DashboardCore

/// Manual timing of a steady-state refresh on the real logs (final review A4). Sources are only read; the database,
/// the hook log and sessions.json live in a temporary directory. Run with:
/// `XENEON_AI_DASHBOARD_PERF=1 swift test -c release -Xswiftc -enable-testing --filter steadyStateRefreshTiming`
@Test(.enabled(if: ProcessInfo.processInfo.environment["XENEON_AI_DASHBOARD_PERF"] != nil))
func steadyStateRefreshTiming() async throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("perf-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    let real = SourcePaths.standard
    let paths = SourcePaths(claudeProjects: real.claudeProjects, codexSessions: real.codexSessions,
                            dataDir: temp, claudeSettings: temp.appendingPathComponent("settings.json"))
    let engine = DashboardEngine(paths: paths, store: try UsageStore(databaseURL: paths.database))
    let newest = SourceFileScanner.files(under: paths.claudeProjects) { $0.pathExtension == AppConstants.jsonlExtension }
        .files.max { modified($0.url) < modified($1.url) }
    let changed: Set<String> = newest.map { [$0.url.path] } ?? []

    let clock = ContinuousClock()
    let first = try await clock.measure { _ = try await engine.refresh(now: Date()) }
    var full: [Duration] = []
    var incremental: [Duration] = []
    var rebuilds: [Duration] = []
    for _ in 0..<10 {
        full.append(try await clock.measure { _ = try await engine.refresh(now: Date(), scope: .all) })
        incremental.append(try await clock.measure { _ = try await engine.refresh(now: Date(), scope: .changed(changed)) })
        rebuilds.append(try await clock.measure { _ = try await engine.rebuild(now: Date()) })
    }
    print("""
    [perf] first import: \(first)
    [perf] full-scan refresh (60 s safety net) median: \(median(full))
    [perf] changed-path refresh (\(newest?.url.lastPathComponent ?? "none")) median: \(median(incremental))
    [perf] rebuild (5 s tick) median: \(median(rebuilds))
    """)
}

private func median(_ durations: [Duration]) -> Duration {
    durations.sorted()[durations.count / 2]
}

private func modified(_ url: URL) -> Date {
    (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
}
