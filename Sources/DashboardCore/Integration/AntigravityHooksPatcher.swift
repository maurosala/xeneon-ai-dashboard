/// Pure edits of an Antigravity `hooks.json` object. Our entry is only the top-level key `xeneon-ai-dashboard`
/// (`AntigravityHooksKeys.hookEntryName`): install replaces its whole value with a freshly built one (so stale
/// binary paths and shapes go), teardown removes the key, every other key is foreign and never touched, even when
/// its commands mention our binary. File I/O lives in `AntigravityHooksInstaller`.
public enum AntigravityHooksPatcher {
    private typealias K = AntigravityHooksKeys
    private typealias Object = [String: Any]

    public static func install(into config: [String: Any], hookBinary: String) -> [String: Any] {
        var result = config
        result[K.hookEntryName] = entry(hookBinary: hookBinary)
        return result
    }

    public static func uninstall(from config: [String: Any]) -> [String: Any] {
        var result = config
        result[K.hookEntryName] = nil
        return result
    }

    /// `{}`: nothing left worth a file, so `teardown` deletes it (a symlinked one is emptied instead).
    public static func isEmpty(_ config: [String: Any]) -> Bool {
        config.isEmpty
    }

    /// Our key holds something other than an object: the file is refused unchanged rather than guessed at.
    public static func hasInvalidEntry(_ config: [String: Any]) -> Bool {
        guard let value = config[K.hookEntryName] else { return false }
        return !(value is Object)
    }

    static func hookCommand(hookBinary: String, event: AntigravityHookEvent) -> String {
        DashboardCommandLine.guarded(
            hookBinary: hookBinary,
            arguments: [ClaudeIntegrationKeys.hookSubcommand, HookRelayKeys.antigravityArgument, event.rawValue],
            missingBinaryLine: event.responseLine
        )
    }

    private static func entry(hookBinary: String) -> Object {
        var entry: Object = [K.enabled: true]
        for event in AntigravityHookEvent.allCases {
            entry[event.rawValue] = eventValue(handler: handler(command: hookCommand(hookBinary: hookBinary, event: event)), event: event)
        }
        return entry
    }

    /// The one place the shape per event is chosen: tool events wrap the handler in a matcher group.
    private static func eventValue(handler: Object, event: AntigravityHookEvent) -> [Object] {
        guard K.matcherEvents.contains(event) else { return [handler] }
        return [[K.matcher: K.matchAll, K.hooks: [handler]]]
    }

    private static func handler(command: String) -> Object {
        [K.type: K.commandType, K.command: command, K.timeout: K.timeoutSeconds]
    }
}
