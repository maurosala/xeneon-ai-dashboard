/// Fixed values of the `codex app-server` JSON-RPC protocol (codex-cli 0.174).
enum CodexAppServerKeys {
    // MARK: Methods
    static let initializeMethod = "initialize"
    static let initializedMethod = "initialized"
    static let accountReadMethod = "account/read"
    static let rateLimitsReadMethod = "account/rateLimits/read"
    static let rateLimitsUpdatedMethod = "account/rateLimits/updated"
    static let accountUpdatedMethod = "account/updated"

    // MARK: Client info sent with `initialize`
    static let clientName = "edge_dashboard"
    static let clientTitle = "Edge Dashboard"

    // MARK: Envelope keys
    static let id = "id"
    static let method = "method"
    static let params = "params"
    static let result = "result"
    static let error = "error"
    static let code = "code"
    static let message = "message"

    // MARK: Account keys
    static let account = "account"
    static let accountType = "type"
    static let planType = "planType"
    static let chatgptType = "chatgpt"
    static let apiKeyType = "apiKey"

    // MARK: Rate-limit keys
    static let rateLimits = "rateLimits"
    static let rateLimitsByLimitId = "rateLimitsByLimitId"
    static let primary = "primary"
    static let secondary = "secondary"
    static let usedPercent = "usedPercent"
    static let windowDurationMins = "windowDurationMins"
    static let resetsAt = "resetsAt"
    static let rateLimitReachedType = "rateLimitReachedType"
    /// Highest `usedPercent` taken as real: over quota (above 100) is legitimate, a value beyond this is garbage.
    static let maxPlausiblePercent = 1000.0
    /// The bucket the dashboard shows from `rateLimitsByLimitId`.
    static let codexLimitId = "codex"

    /// JSON-RPC "method not found": the reply to every server request, which the dashboard never serves.
    static let methodNotFoundCode = -32601
    static let methodNotFoundMessage = "Method not found"
    /// Plan shown when the server sends no `planType`.
    static let unknownPlan = "unknown"
}
