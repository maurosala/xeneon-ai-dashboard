import Foundation

/// Pure edits of a Claude Code `settings.json` object: adds the dashboard hooks and wraps the status line,
/// never altering foreign entries. File I/O (backup, saving the original status line) lives in `ClaudeSettingsInstaller`.
///
/// Our entries are recognised by shape, not by path (`isDashboardCommand`): installing from a new location
/// replaces those left by an old one, and an old wrapper is never mistaken for the user's status line.
public enum ClaudeSettingsPatcher {
    private typealias K = ClaudeIntegrationKeys
    private typealias Object = [String: Any]

    /// Upgrades in place: removes every entry of ours that is not exactly what `ClaudeHookEvent.subscription` asks
    /// for (other path, old sync form, wrong matcher), appends the wanted group of each event unless an identical
    /// one is already there, and points `statusLine` at the wrapper. Foreign entries are never touched. Save the
    /// original `statusLine` (when it is not `isWrapperStatusLine`) before writing the result.
    public static func install(into settings: [String: Any], hookBinary: String) -> [String: Any] {
        let wanted = ClaudeHookEvent.allCases.map { wantedEntry(hookBinary: hookBinary, event: $0) }
        var result = settings
        var hooks = settings[K.hooks] as? Object ?? [:]
        hooks = removingHooks(from: hooks, whereEntry: { matcher, handler in
            guard let command = handler[K.command] as? String, isDashboardCommand(command) else { return false }
            return !wanted.contains { $0.matcher == matcher && $0.handler.isEqual(to: handler) }
        }) ?? hooks
        for (event, entry) in zip(ClaudeHookEvent.allCases, wanted) {
            var groups = hooks[event.rawValue] as? [Any] ?? []
            guard !groups.contains(where: { holds(entry, in: $0) }) else { continue }
            var group: Object = [K.hooks: [entry.handler]]
            group[ClaudeHookKeys.matcher] = entry.matcher
            groups.append(group)
            hooks[event.rawValue] = groups
        }
        result[K.hooks] = hooks

        let current = settings[K.statusLine] as? Object
        var wrapper: Object = [K.type: K.commandType, K.command: statusLineCommand(hookBinary: hookBinary)]
        wrapper[K.padding] = current?[K.padding]
        result[K.statusLine] = wrapper
        return result
    }

    /// Removes every hook entry of ours, whatever its path (dropping groups, event lists and `hooks` only when
    /// that removal empties them). If the current status line is a wrapper, puts back `originalStatusLine`;
    /// nil, or an original that is itself a wrapper, removes the key.
    public static func uninstall(from settings: [String: Any], originalStatusLine: Any?) -> [String: Any] {
        var result = settings
        if let hooks = settings[K.hooks] as? Object, let cleaned = removingHooks(from: hooks, where: isDashboardCommand) {
            result[K.hooks] = cleaned.isEmpty ? nil : cleaned
        }
        if isWrapperStatusLine(settings[K.statusLine]) {
            result[K.statusLine] = isWrapperStatusLine(originalStatusLine) ? nil : originalStatusLine
        }
        return result
    }

    public static func isWrapperStatusLine(_ value: Any?) -> Bool {
        guard let command = (value as? Object)?[K.command] as? String else { return false }
        return isDashboardCommand(command)
    }

    /// True for `<any path>/xeneon-ai-dashboard-hook hook|statusline …`, guarded or in the legacy unguarded form, quoted
    /// or not: `hook <Event>`, `hook claude <Event>` and `hook codex <Event>` alike (`DashboardCommandLine`).
    public static func isDashboardCommand(_ command: String) -> Bool {
        DashboardCommandLine.isDashboardCommand(command)
    }

    /// One hook group as `ClaudeHookEvent.subscription` wants it: `{"matcher"?: m, "hooks": [handler]}`.
    private struct WantedEntry {
        let matcher: String?
        let handler: NSDictionary
    }

    private static func wantedEntry(hookBinary: String, event: ClaudeHookEvent) -> WantedEntry {
        let subscription = event.subscription
        var handler: Object = [
            K.type: K.commandType,
            K.command: hookCommand(hookBinary: hookBinary, event: event),
            K.timeout: K.hookTimeoutSeconds,
        ]
        if subscription.isAsync { handler[ClaudeHookKeys.async] = true }
        return WantedEntry(matcher: subscription.matcher, handler: handler as NSDictionary)
    }

    private static func holds(_ entry: WantedEntry, in group: Any) -> Bool {
        guard let object = group as? Object, object[ClaudeHookKeys.matcher] as? String == entry.matcher else { return false }
        return (object[K.hooks] as? [Any] ?? []).contains { ($0 as? NSDictionary)?.isEqual(to: entry.handler) == true }
    }

    static func hookCommand(hookBinary: String, event: ClaudeHookEvent) -> String {
        DashboardCommandLine.guarded(hookBinary: hookBinary, arguments: [K.hookSubcommand, event.rawValue])
    }

    static func statusLineCommand(hookBinary: String) -> String {
        DashboardCommandLine.guarded(hookBinary: hookBinary, arguments: [K.statusLineSubcommand])
    }

    // MARK: - Helpers (shared with CodexHooksPatcher: hooks.json has the same event → groups → entries shape)

    /// Returns nil when no entry matched, so untouched settings stay exactly as they were.
    static func removingHooks(from hooks: [String: Any], where shouldRemove: (String) -> Bool) -> [String: Any]? {
        removingHooks(from: hooks, whereEntry: { _, handler in
            guard let command = handler[K.command] as? String else { return false }
            return shouldRemove(command)
        })
    }

    /// Same, with a predicate that sees the group's `matcher` and the whole handler object.
    static func removingHooks(from hooks: [String: Any], whereEntry shouldRemove: (String?, [String: Any]) -> Bool) -> [String: Any]? {
        var result = hooks
        var removedAny = false
        for (event, value) in hooks {
            guard let groups = value as? [Any] else { continue }
            var kept: [Any] = []
            var removedHere = false
            for group in groups {
                let stripped = removingEntries(from: group, where: shouldRemove)
                removedHere = removedHere || stripped.removed
                if let remaining = stripped.group { kept.append(remaining) }
            }
            guard removedHere else { continue }
            removedAny = true
            result[event] = kept.isEmpty ? nil : kept
        }
        return removedAny ? result : nil
    }

    private static func removingEntries(from group: Any, where shouldRemove: (String?, Object) -> Bool) -> (group: Any?, removed: Bool) {
        guard var object = group as? Object, let entries = object[K.hooks] as? [Any] else { return (group, false) }
        let matcher = object[ClaudeHookKeys.matcher] as? String
        let kept = entries.filter { entry in
            guard let handler = entry as? Object else { return true }
            return !shouldRemove(matcher, handler)
        }
        guard kept.count != entries.count else { return (group, false) }
        guard !kept.isEmpty else { return (nil, true) }
        object[K.hooks] = kept
        return (object, true)
    }

    static func commands(in groups: [Any]) -> [String] {
        groups.flatMap { group -> [String] in
            let entries = (group as? Object)?[K.hooks] as? [Any] ?? []
            return entries.compactMap { ($0 as? Object)?[K.command] as? String }
        }
    }
}
