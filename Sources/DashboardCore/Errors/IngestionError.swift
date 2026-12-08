/// Failure of a whole ingestion pass. Failures of single files are not thrown: see `IngestionService.lastErrors`.
public enum IngestionError: Error, Equatable, CustomStringConvertible, Sendable {
    /// No source could be read and at least one failed; `errors` describes each failure.
    case nothingReadable(errors: [String])

    public var description: String {
        switch self {
        case .nothingReadable(let errors):
            return "No source could be read: " + errors.joined(separator: "; ")
        }
    }
}
