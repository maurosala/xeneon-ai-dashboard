import Foundation

/// Appends one `{"ts":…,"event":…,"payload":…}` line per hook call to `hook-events.jsonl`; the payload keeps only
/// the fields the dashboard reads.
public enum HookEventRecorder {
    private typealias K = ClaudeIntegrationKeys
    private static let filePermissions: mode_t = 0o600

    /// One `O_APPEND` write per line, so concurrent hooks from several sessions never interleave within a line.
    public static func record(event: String, stdin: Data, paths: SourcePaths, now: Date = Date()) throws {
        try record(provider: .claude, event: event, stdin: stdin, paths: paths, now: now)
    }

    /// Codex lines carry `"provider":"codex"`; Claude lines keep their original shape (no `provider` key).
    public static func record(provider: Provider, event: String, stdin: Data, paths: SourcePaths, now: Date = Date()) throws {
        let line = try line(provider: provider, event: event, stdin: stdin, now: now)
        try FileManager.default.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
        try append(line, to: paths.hookEvents)
    }

    /// Only `ClaudeIntegrationKeys.keptPayloadFields` of the stdin object are kept (Ruling R7): never the prompt
    /// or the tool input. Stdin that is not a JSON object keeps nothing (empty payload).
    static func line(provider: Provider = .claude, event: String, stdin: Data, now: Date) throws -> Data {
        let payload = stdin.count > AppConstants.hookStdinLimit ? [:] : trimmedPayload(stdin)
        var object: [String: Any] = [K.lineTimestamp: now.timeIntervalSince1970, K.lineEvent: event, K.linePayload: payload]
        if provider != .claude { object[HookRelayKeys.lineProvider] = provider.rawValue }
        var data = try JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
        data.append(K.lineSeparator)
        return data
    }

    private static func trimmedPayload(_ stdin: Data) -> [String: Any] {
        guard let object = (try? JSONSerialization.jsonObject(with: stdin)) as? [String: Any] else { return [:] }
        return object.filter { K.keptPayloadFields.contains($0.key) }
    }

    private static func append(_ data: Data, to url: URL) throws {
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, filePermissions)
        guard fd >= 0 else { throw IntegrationError.fileOperation(operation: "open", path: url.path, code: errno) }
        defer { close(fd) }
        let written = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        guard written == data.count else {
            throw IntegrationError.fileOperation(operation: "write", path: url.path, code: written < 0 ? errno : EIO)
        }
    }
}
