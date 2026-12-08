/// Failure of a `claude agents --json --all` read.
public enum ClaudeAgentsError: Error, Equatable, CustomStringConvertible, Sendable {
    /// The output is not a JSON array.
    case unsupportedFormat
    /// The command exited with a non-zero status.
    case exitStatus(Int32)
    case timedOut
    /// The output went past the cap: a cut array is not trusted.
    case outputTooLarge

    public var description: String {
        switch self {
        case .unsupportedFormat: "claude agents: unsupported output"
        case .exitStatus(let status): "claude agents: exit status \(status)"
        case .timedOut: "claude agents: timed out"
        case .outputTooLarge: "claude agents: output too large"
        }
    }
}
