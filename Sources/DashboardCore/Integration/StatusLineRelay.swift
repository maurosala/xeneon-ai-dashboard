import Foundation

/// The `statusline` subcommand: records Claude limits from the status-line stdin, then relays the user's
/// original status-line command (same stdin, stdout passed through unchanged).
public enum StatusLineRelay {
    private typealias K = ClaudeIntegrationKeys

    /// Writes `claude-limits.json` = `{"observed_at":<epoch s>,"rate_limits":<raw stdin object>}` atomically,
    /// only when `ClaudeLimitsParser` recognises the limits. Returns whether a file was written.
    @discardableResult
    public static func saveLimits(statusLineInput: Data, paths: SourcePaths, now: Date = Date()) throws -> Bool {
        guard ClaudeLimitsParser.parse(data: statusLineInput, observedAt: now) != nil,
              let root = try JSONSerialization.jsonObject(with: statusLineInput) as? [String: Any],
              let rates = root[K.rateLimits]
        else { return false }
        let saved: [String: Any] = [K.observedAt: now.timeIntervalSince1970, K.rateLimits: rates]
        let data = try JSONSerialization.data(withJSONObject: saved, options: [.sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
        try data.write(to: paths.claudeLimits, options: .atomic)
        return true
    }

    /// Stdout of the original status-line command; empty when none was saved, it failed or timed out,
    /// or relaying would recurse (see `originalCommand`).
    public static func originalOutput(statusLineInput: Data, paths: SourcePaths,
                                      environment: [String: String] = ProcessInfo.processInfo.environment) -> Data {
        guard let command = originalCommand(paths: paths, environment: environment) else { return Data() }
        var childEnvironment = environment
        childEnvironment[K.relayMarkerEnvironmentKey] = K.relayMarkerValue
        return ShellCommandRunner.run(command, stdin: statusLineInput, environment: childEnvironment,
                                      timeout: K.statusLineTimeout, killGrace: K.statusLineKillGrace)
    }

    /// Recursion guard: nil when we are already running inside a relayed original (environment marker)
    /// or when the saved original is itself one of our wrappers, from any path.
    static func originalCommand(paths: SourcePaths, environment: [String: String]) -> String? {
        guard environment[K.relayMarkerEnvironmentKey] == nil,
              let data = try? Data(contentsOf: paths.originalStatusLine),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = object[K.command] as? String, !command.isEmpty,
              !ClaudeSettingsPatcher.isDashboardCommand(command)
        else { return nil }
        return command
    }
}
