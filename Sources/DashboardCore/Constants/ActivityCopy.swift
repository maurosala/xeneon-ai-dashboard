/// Words of the Activity Stream that Core owns (design §3): the source labels, uppercase as shown, and the text of
/// each stream row. Only enum labels and tool names: never the text of a request.
public enum ActivityCopy {
    public static let hooksSource = "HOOKS"
    public static let claudeAgentsSource = "CLAUDE AGENTS"

    public static let needsApproval = "Needs approval"
    public static let needsAnswer = "Needs answer"
    public static let proposesPlan = "Proposes a plan"
    public static let answerReady = "Answer ready"
    public static let working = "Working"
    public static let usingPrefix = "Using"
    public static let error = "Error"
    public static let idle = "Idle"
    public static let ended = "Ended"
    /// Between a row's phrase and its detail: "Error · Usage limit reached".
    public static let detailSeparator = " · "

    /// The category of the API error that ended a Claude turn (`StopFailure`, Global Constraints).
    public static func stopFailure(_ kind: StopFailureKind) -> String {
        switch kind {
        case .rateLimit: "Usage limit reached"
        case .authenticationFailed: "Authentication failed"
        case .oauthOrgNotAllowed: "Organization not allowed"
        case .accountOnHold: "Account on hold"
        case .billingError: "Billing problem"
        case .invalidRequest: "Invalid request"
        case .modelNotFound: "Model not found"
        case .serverError: "Server error"
        case .maxOutputTokens: "Response too long"
        case .cloudCredentialError: "Invalid cloud credentials"
        case .unknown: "Unknown error"
        }
    }
}
