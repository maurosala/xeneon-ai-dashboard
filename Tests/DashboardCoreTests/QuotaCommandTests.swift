import Foundation
import Testing
@testable import DashboardCore

/// The `quota` command end to end: arguments, a database on disk, stdout, stderr and exit code.
struct QuotaCommandTests {
    private static let now = Date(timeIntervalSince1970: 1_796_780_000)
    private static let utc = TimeZone(identifier: "UTC")!

    /// A folder of its own, removed afterwards; the database inside is created only when a test seeds it.
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("quota-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private func reading(_ provider: Provider, used: Double, source: QuotaSource) -> ProviderLimits {
        ProviderLimits(
            provider: provider,
            fiveHour: LimitWindow(usedPercent: used, windowMinutes: 300, resetsAt: Self.now.addingTimeInterval(7200)),
            weekly: nil, observedAt: Self.now.addingTimeInterval(-40), source: source
        )
    }

    private func run(_ arguments: [String], database: URL) -> QuotaCommandResult {
        QuotaCommand.run(arguments: arguments, databaseURL: database, now: Self.now, timeZone: Self.utc)
    }

    @Test func parsesFlagsInAnyOrder() {
        #expect(QuotaCommand.parse(["--provider", "codex", "--json"]) == QuotaCommand.Options(json: true, provider: .codex))
        #expect(QuotaCommand.parse(["--json"]) == QuotaCommand.Options(json: true, provider: nil))
        #expect(QuotaCommand.parse([]) == QuotaCommand.Options(json: false, provider: nil))
    }

    @Test(arguments: [["--provider", "gpt"], ["--json", "--json"], ["extra"], ["--provider"], ["--provider", "codex", "--provider", "claude"]])
    func rejectsBadArguments(_ arguments: [String]) {
        #expect(QuotaCommand.parse(arguments) == nil)
    }

    @Test func badArgumentsExitTwoWithUsage() throws {
        try withFolder { folder in
            let result = run(["--provider", "gpt"], database: folder.appendingPathComponent("dashboard.sqlite"))
            #expect(result.exitCode == 2)
            #expect(result.stdout.isEmpty)
            #expect(result.stderr == QuotaCommandCopy.usage + "\n")
        }
    }

    @Test func missingDatabaseExitsOneAndCreatesNothing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("absent-\(UUID().uuidString)")
        let result = run(["--json"], database: folder.appendingPathComponent("dashboard.sqlite"))
        #expect(result.exitCode == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr == QuotaCommandCopy.noReadings + "\n")
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func emptyDatabaseExitsOne() throws {
        try withFolder { folder in
            let database = folder.appendingPathComponent("dashboard.sqlite")
            _ = try UsageStore(databaseURL: database)
            let result = run([], database: database)
            #expect(result.exitCode == 1)
            #expect(result.stdout.isEmpty)
            #expect(result.stderr == QuotaCommandCopy.noReadings + "\n")
        }
    }

    @Test func providerFilterKeepsOne() throws {
        try withFolder { folder in
            let database = folder.appendingPathComponent("dashboard.sqlite")
            let writer = try UsageStore(databaseURL: database)
            try writer.saveReading(reading(.codex, used: 44, source: .codexAppServer))
            try writer.saveReading(reading(.antigravity, used: 12, source: .antigravityCLI))

            let result = run(["--provider", "codex", "--json"], database: database)
            #expect(result.exitCode == 0)
            #expect(result.stderr.isEmpty)
            let json = try #require(try JSONSerialization.jsonObject(with: result.stdout) as? [String: Any])
            let providers = try #require(json["providers"] as? [[String: Any]])
            #expect(providers.map { $0["provider"] as? String } == ["codex"])
        }
    }

    @Test func filterOnAProviderWithoutReadingsExitsOne() throws {
        try withFolder { folder in
            let database = folder.appendingPathComponent("dashboard.sqlite")
            let writer = try UsageStore(databaseURL: database)
            try writer.saveReading(reading(.codex, used: 44, source: .codexAppServer))

            let result = run(["--provider", "claude"], database: database)
            #expect(result.exitCode == 1)
            #expect(result.stdout.isEmpty)
        }
    }

    @Test func defaultOutputIsText() throws {
        try withFolder { folder in
            let database = folder.appendingPathComponent("dashboard.sqlite")
            let writer = try UsageStore(databaseURL: database)
            let codex = reading(.codex, used: 44, source: .codexAppServer)
            try writer.saveReading(codex)

            let result = run([], database: database)
            let expected = QuotaReportFormatter.text(
                QuotaReportBuilder.report(readings: [.codex: [codex]], now: Self.now), now: Self.now, timeZone: Self.utc
            )
            #expect(result.exitCode == 0)
            #expect(String(decoding: result.stdout, as: UTF8.self) == expected)
        }
    }

    @Test func unreadableRowExitsOne() throws {
        try withFolder { folder in
            let database = folder.appendingPathComponent("dashboard.sqlite")
            _ = try UsageStore(databaseURL: database)
            try SQLiteConnection(path: database.path).run(
                "INSERT INTO limit_readings(provider, source, json, observed_at) VALUES('codex', 'codexAppServer', 'not json', 1)",
                []
            )
            let result = run([], database: database)
            #expect(result.exitCode == 1)
            #expect(result.stdout.isEmpty)
            #expect(result.stderr.hasPrefix(QuotaCommandCopy.unreadable))
        }
    }
}
