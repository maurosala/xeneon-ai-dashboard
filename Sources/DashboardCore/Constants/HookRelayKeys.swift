import Foundation

/// Fixed values of the hook relay: CLI provider arguments, the line `provider` key and the response body.
enum HookRelayKeys {
    static let claudeArgument = "claude"
    static let codexArgument = "codex"
    static let antigravityArgument = "antigravity"
    static let providerArguments: [String: Provider] = [
        claudeArgument: .claude, codexArgument: .codex, antigravityArgument: .antigravity,
    ]
    static let lineProvider = "provider"
    static let emptyResponse = "{}\n"
}
