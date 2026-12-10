import Foundation

/// Fixed values of the Antigravity hook integration (docs [AG7]): stdin keys, the tool and termination values the
/// mapping reads, surface data dirs, relay responses and the `hooks.json` entry.
enum AntigravityHooksKeys {
    // MARK: Stdin keys
    static let conversationId = "conversationId"
    static let hookEventName = "hookEventName"
    static let cwd = "cwd"
    static let workspacePaths = "workspacePaths"
    static let modelName = "modelName"
    static let stepIdx = "stepIdx"
    static let invocationNum = "invocationNum"
    static let fullyIdle = "fullyIdle"
    static let terminationReason = "terminationReason"
    static let continuationActive = "continuationActive"
    static let toolCall = "toolCall"
    static let toolCallId = "id"
    static let toolCallName = "name"
    /// Read only to derive `surface`, never stored.
    static let transcriptPath = "transcriptPath"
    /// Added to the recorded payload: an `AntigravitySurface` raw value.
    static let surface = "surface"

    // MARK: Kept payload fields by JSON shape (R7, R6). `toolCall` is reduced to `toolCallKeptFields`; everything
    // else (`lastUserInput`, `toolCall.args`, `transcriptPath`, `artifactDirectoryPath`, `error`…) is dropped.
    static let keptStringFields: Set<String> = [conversationId, hookEventName, cwd, modelName, terminationReason]
    static let keptStringArrayFields: Set<String> = [workspacePaths]
    static let keptNumberFields: Set<String> = [stepIdx, invocationNum]
    static let keptBooleanFields: Set<String> = [fullyIdle, continuationActive]
    static let toolCallKeptFields: Set<String> = [toolCallId, toolCallName]

    // MARK: Values the mapping reads
    /// The only tool that makes a question wait; no other event makes a permission wait (spec §7.5).
    static let askQuestionTool = "ask_question"
    static let userCanceledReason = "USER_CANCELED"
    static let errorReason = "ERROR"

    // MARK: Surface: `~/.gemini/<data dir>/…`, matched by path component, never by string prefix
    static let dataRootComponent = ".gemini"
    static let surfaceDataDirs: [String: AntigravitySurface] = [
        "antigravity": .app, "antigravity-cli": .cli, "antigravity-ide": .ide,
    ]
    static let pathSeparator: Character = "/"

    // MARK: Relay responses, one line each: `PreToolUse` always allows, every other event gets an empty object.
    // Single-quoted into the hook commands (`DashboardCommandLine`): never a single quote or a newline in them.
    static let allowResponseLine = #"{"decision":"allow"}"#
    static let emptyResponseLine = "{}"
    static let responseLineEnd = "\n"

    // MARK: hooks.json entry
    static let hookEntryName = "xeneon-ai-dashboard"
    /// Handler timeout key and value, in seconds.
    static let timeout = "timeout"
    static let timeoutSeconds = 5
    static let enabled = "enabled"
    static let matcher = "matcher"
    static let hooks = "hooks"
    static let type = "type"
    static let command = "command"
    static let commandType = "command"
    /// Matches every tool; the only matcher we write.
    static let matchAll = "*"
    /// Events that take `[{"matcher", "hooks": [handler]}]`; the others take handlers directly (docs [AG7]; the
    /// docs' example is inconsistent, to be verified live). The one place this shape choice is made.
    static let matcherEvents: Set<AntigravityHookEvent> = [.preToolUse, .postToolUse]

    // MARK: Location: `~/.gemini/config/hooks.json`, shared by App, CLI and IDE
    static let hooksDirectory = ".gemini/config"
    static let hooksFileName = "hooks.json"
    /// Test-only override, read by `SourcePaths.resolved(environment:)`.
    static let hooksEnvironmentKey = "XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS"
}
