/// Fixed values of the `codex app-server` JSON-RPC protocol (codex-cli 0.174) and of finding the binary.
@usableFromInline
enum CodexAppServerKeys {
    // MARK: Binary lookup, in this order (no login-shell PATH)
    static let binaryEnvironmentKey = "CODEX_BINARY"
    /// Relative to the home directory.
    static let userBinaryPath = ".local/bin/codex"
    static let systemBinaryPaths = [
        "/opt/homebrew/bin/codex",
        "/usr/local/bin/codex",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
    ]
    /// Arguments that start the JSON-RPC server on stdio (a default argument of a public init, hence inlinable).
    @usableFromInline static let appServerArguments = ["app-server"]

    // MARK: Methods
    static let initializeMethod = "initialize"
    static let initializedMethod = "initialized"
    static let accountReadMethod = "account/read"
    static let rateLimitsReadMethod = "account/rateLimits/read"
    static let rateLimitsUpdatedMethod = "account/rateLimits/updated"
    static let accountUpdatedMethod = "account/updated"
    /// Asked once per untitled Codex session (the hook `session_id` is the thread id), only on a live connection.
    static let threadReadMethod = "thread/read"
    static let threadNameUpdatedMethod = "thread/name/updated"

    // MARK: Client info sent with `initialize`
    static let clientName = "xeneon_ai_dashboard"
    static let clientTitle = "Xeneon AI Dashboard"
    /// Keep in step with the repository's `VERSION` file.
    static let clientVersion = "1.0.1"
    static let clientInfo = "clientInfo"
    static let clientInfoName = "name"
    static let clientInfoTitle = "title"
    static let clientInfoVersion = "version"

    // MARK: Envelope keys
    static let id = "id"
    static let method = "method"
    static let params = "params"
    static let result = "result"
    static let error = "error"
    static let code = "code"
    static let message = "message"

    // MARK: Request params
    /// `account/read`: always `false`, so the server never refreshes the sign-in token for the dashboard.
    static let refreshToken = "refreshToken"
    /// `account/rateLimits/read`: always `true`, the dashboard shows no reset credits.
    static let excludeResetCreditDetails = "excludeResetCreditDetails"

    // MARK: Thread keys. Only `name` is read: never `preview` or `first_user_message`, they hold prompt text.
    static let threadId = "threadId"
    /// `thread/read`: always `false`, the dashboard reads no turn.
    static let includeTurns = "includeTurns"
    static let thread = "thread"
    static let threadName = "name"
    /// `thread/name/updated`: the new name, or null.
    static let updatedThreadName = "threadName"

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
    /// Which limit a bucket belongs to; compared with `codexLimitId`.
    static let limitId = "limitId"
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
