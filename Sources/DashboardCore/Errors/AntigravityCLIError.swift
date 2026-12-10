/// Failure of an `agy` run.
public enum AntigravityCLIError: Error, Equatable, CustomStringConvertible, Sendable {
    /// An output that does not have the expected shape.
    case unsupportedFormat(String)
    /// The process ended with this non-zero status.
    case exited(Int32)
    case timedOut
    /// Stdout went past the output limit: it is not trusted.
    case outputTooLarge
    case launchFailed(String)

    public var description: String {
        switch self {
        case .unsupportedFormat(let reason): "agy: unsupported format (\(reason))"
        case .exited(let status): "agy: exit status \(status)"
        case .timedOut: "agy: timed out"
        case .outputTooLarge: "agy: output too large"
        case .launchFailed(let reason): "agy: launch failed (\(reason))"
        }
    }
}
