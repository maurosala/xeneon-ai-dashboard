/// Failure of a `codex app-server` exchange.
public enum CodexAppServerError: Error, Equatable, CustomStringConvertible, Sendable {
    /// A message or result that does not have the expected shape.
    case unsupportedFormat(String)
    /// The exchange broke on a line that was not this request's result (`CodexQuotaService` turns the connection's
    /// `.unsupportedFormat` into this): retried on a new connection, never taken for an unsupported version.
    case unreadableStream(String)
    /// The server answered a request with a JSON-RPC error.
    case rpc(code: Int, message: String)
    case timedOut
    /// The server process ended with this status.
    case processExited(Int32)
    case launchFailed(String)
    /// A stdout line went past the cap: it is not trusted.
    case lineTooLong

    public var description: String {
        switch self {
        case .unsupportedFormat(let reason): "codex app-server: unsupported format (\(reason))"
        case .unreadableStream(let reason): "codex app-server: unreadable stream (\(reason))"
        case .rpc(let code, let message): "codex app-server: error \(code) \(message)"
        case .timedOut: "codex app-server: timed out"
        case .processExited(let status): "codex app-server: exit status \(status)"
        case .launchFailed(let reason): "codex app-server: launch failed (\(reason))"
        case .lineTooLong: "codex app-server: line too long"
        }
    }
}
