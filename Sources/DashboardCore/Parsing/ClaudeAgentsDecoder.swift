import Foundation

/// Decodes `claude agents --json --all` tolerantly: unknown fields are ignored, mistyped fields become nil, unknown
/// `status`/`state`/`waitingFor` values become `.unknown`, and array elements that are not objects are skipped.
/// Only an output that is not a JSON array throws (`ClaudeAgentsError.unsupportedFormat`).
public enum ClaudeAgentsDecoder {
    private typealias K = ClaudeAgentsKeys

    public static func decode(_ data: Data) throws -> [ClaudeAgentEntry] {
        guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else {
            throw ClaudeAgentsError.unsupportedFormat
        }
        return array.compactMap { ($0 as? [String: Any]).map(entry) }
    }

    /// The entries of a finished run; a timeout, a non-zero exit or a cut output is an error, never an empty list.
    public static func decode(_ result: ProcessResult) throws -> [ClaudeAgentEntry] {
        if result.timedOut { throw ClaudeAgentsError.timedOut }
        if result.status != 0 { throw ClaudeAgentsError.exitStatus(result.status) }
        if result.truncated { throw ClaudeAgentsError.outputTooLarge }
        return try decode(result.stdout)
    }

    private static func entry(_ object: [String: Any]) -> ClaudeAgentEntry {
        ClaudeAgentEntry(
            pid: integer(object[K.pid]).flatMap { Int32(exactly: $0) },
            cwd: object[K.cwd] as? String,
            kind: object[K.kind] as? String,
            startedAt: integer(object[K.startedAt]).map {
                Date(timeIntervalSince1970: Double($0) / AppConstants.millisecondsPerSecond)
            },
            sessionId: object[K.sessionId] as? String,
            name: object[K.name] as? String,
            status: (object[K.status] as? String).map { ClaudeAgentStatus(rawValue: $0) ?? .unknown },
            state: (object[K.state] as? String).map { ClaudeAgentTaskState(rawValue: $0) ?? .unknown },
            id: object[K.id] as? String,
            waitingFor: (object[K.waitingFor] as? String).map { ClaudeAgentWaitingFor(rawValue: $0) ?? .unknown }
        )
    }

    /// A JSON number with an integral value (booleans excluded: they bridge to NSNumber too).
    private static func integer(_ value: Any?) -> Int64? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return Int64(exactly: number.doubleValue)
    }
}
