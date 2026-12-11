import Foundation

/// What `QuotaCommand.run` hands back to the CLI: written as is, then the process exits with `exitCode`.
public struct QuotaCommandResult: Equatable, Sendable {
    public let stdout: Data
    public let stderr: String
    public let exitCode: Int32
}

/// `xeneon-ai-dashboard-hook quota [--json] [--provider claude|codex|antigravity]`: what is left of each provider's
/// quota, read from the dashboard's database. Opens it read-only, writes nothing, calls no network. Exit codes: 0 with
/// output; 1 without a database, without a reading or when it cannot be read (stdout empty); 2 for bad arguments.
public struct QuotaCommand {
    private typealias Copy = QuotaCommandCopy
    static let successCode: Int32 = 0
    static let noReadingsCode: Int32 = 1
    static let usageCode: Int32 = 2

    public struct Options: Equatable, Sendable {
        public let json: Bool
        public let provider: Provider?
    }

    /// The arguments after `quota`: `--json` and `--provider <name>` at most once each, in any order, nothing else.
    public static func parse(_ arguments: [String]) -> Options? {
        var json = false
        var provider: Provider?
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            switch argument {
            case Copy.jsonFlag where !json:
                json = true
            case Copy.providerFlag where provider == nil:
                guard let name = remaining.popFirst(), let value = Provider(rawValue: name) else { return nil }
                provider = value
            default:
                return nil
            }
        }
        return Options(json: json, provider: provider)
    }

    public static func run(arguments: [String], databaseURL: URL, now: Date, timeZone: TimeZone) -> QuotaCommandResult {
        guard let options = parse(arguments) else { return failure(Copy.usage, code: usageCode) }
        guard FileManager.default.fileExists(atPath: databaseURL.path) else { return failure(Copy.noReadings) }
        let report: QuotaReport
        do {
            let store = try UsageStore(readOnlyDatabaseURL: databaseURL)
            let providers = options.provider.map { [$0] } ?? Provider.allCases
            var readings: [Provider: [ProviderLimits]] = [:]
            for provider in providers { readings[provider] = try store.readings(for: provider) }
            report = QuotaReportBuilder.report(readings: readings, now: now)
        } catch {
            return failure(Copy.unreadable + "\(error)")
        }
        guard !report.providers.isEmpty else { return failure(Copy.noReadings) }
        guard options.json else {
            let text = QuotaReportFormatter.text(report, now: now, timeZone: timeZone)
            return QuotaCommandResult(stdout: Data(text.utf8), stderr: "", exitCode: successCode)
        }
        do {
            return QuotaCommandResult(stdout: try QuotaReportFormatter.json(report) + Data("\n".utf8), stderr: "", exitCode: successCode)
        } catch {
            return failure(Copy.unencodable + "\(error)")
        }
    }

    private static func failure(_ message: String, code: Int32 = noReadingsCode) -> QuotaCommandResult {
        QuotaCommandResult(stdout: Data(), stderr: message + "\n", exitCode: code)
    }
}
