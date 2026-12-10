/// Pure edits of a Codex `hooks.json` object: one dashboard hook group per `CodexHookEvent`, never altering
/// foreign keys or groups. Our entries are recognised by shape (`ClaudeSettingsPatcher.isDashboardCommand`),
/// so installing from a new location replaces those left by an old one. File I/O lives in `CodexHooksInstaller`.
public enum CodexHooksPatcher {
    private typealias K = CodexHooksKeys
    private typealias Object = [String: Any]

    /// Removes our entries from other locations and appends, per event, a group without `matcher` holding one
    /// command handler (unless the exact command is already there).
    public static func install(into config: [String: Any], hookBinary: String) -> [String: Any] {
        let wanted = Set(CodexHookEvent.allCases.map { hookCommand(hookBinary: hookBinary, event: $0) })
        var result = config
        var hooks = config[K.hooks] as? Object ?? [:]
        hooks = ClaudeSettingsPatcher.removingHooks(from: hooks) {
            ClaudeSettingsPatcher.isDashboardCommand($0) && !wanted.contains($0)
        } ?? hooks
        for event in CodexHookEvent.allCases {
            let command = hookCommand(hookBinary: hookBinary, event: event)
            var groups = hooks[event.rawValue] as? [Any] ?? []
            guard !ClaudeSettingsPatcher.commands(in: groups).contains(command) else { continue }
            groups.append([K.hooks: [handler(command: command, event: event)]])
            hooks[event.rawValue] = groups
        }
        result[K.hooks] = hooks
        return result
    }

    /// Removes every entry of ours, whatever its path, dropping groups, events and `hooks` only when that
    /// removal empties them. Check the result with `isEmpty`.
    public static func uninstall(from config: [String: Any]) -> [String: Any] {
        var result = config
        if let hooks = config[K.hooks] as? Object,
           let cleaned = ClaudeSettingsPatcher.removingHooks(from: hooks, where: ClaudeSettingsPatcher.isDashboardCommand) {
            result[K.hooks] = cleaned.isEmpty ? nil : cleaned
        }
        return result
    }

    /// `{}` or `{"hooks":{}}`: nothing left worth a file, so `teardown` deletes it.
    public static func isEmpty(_ config: [String: Any]) -> Bool {
        config.allSatisfy { key, value in key == K.hooks && (value as? Object)?.isEmpty == true }
    }

    static func hookCommand(hookBinary: String, event: CodexHookEvent) -> String {
        DashboardCommandLine.guarded(
            hookBinary: hookBinary,
            arguments: [ClaudeIntegrationKeys.hookSubcommand, HookRelayKeys.codexArgument, event.rawValue]
        )
    }

    /// Async with a short timeout, so a slow dashboard never holds Codex up; `SessionEnd` runs in line. Events
    /// Codex caps (`SessionEnd`, `Interrupt`) get the capped 3 s timeout instead of the usual 5 s.
    private static func handler(command: String, event: CodexHookEvent) -> Object {
        let isSessionEnd = event == .sessionEnd
        return [
            K.type: K.commandType,
            K.command: command,
            K.async: !isSessionEnd,
            K.timeout: K.cappedTimeoutEvents.contains(event) ? K.cappedTimeoutSeconds : K.asyncTimeoutSeconds,
        ]
    }
}
