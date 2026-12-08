import Foundation

/// Fixed values of the hook relay: CLI provider arguments, the line `provider` key and the response body.
enum HookRelayKeys {
    static let providerArguments: [String: Provider] = ["claude": .claude, "codex": .codex]
    static let lineProvider = "provider"
    static let emptyResponse = "{}\n"
}
