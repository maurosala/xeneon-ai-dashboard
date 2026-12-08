import Foundation

/// Pure edits of a Claude Code `settings.json` object: adds the dashboard hooks and wraps the status line,
/// never altering foreign entries. File I/O (backup, saving the original status line) lives in `ClaudeSettingsInstaller`.
///
/// Our entries are recognised by shape, not by path (`isDashboardCommand`): installing from a new location
/// replaces those left by an old one, and an old wrapper is never mistaken for the user's status line.
public enum ClaudeSettingsPatcher {
    private typealias K = ClaudeIntegrationKeys
    private typealias Object = [String: Any]
    private static let dashboardSubcommands: Set<String> = [K.hookSubcommand, K.statusLineSubcommand]

    /// Removes our entries from other locations, appends one hook group per `ClaudeHookEvent` (unless the
    /// exact command is already there) and points `statusLine` at the wrapper. Save the original `statusLine`
    /// (when it is not `isWrapperStatusLine`) before writing the result.
    public static func install(into settings: [String: Any], hookBinary: String) -> [String: Any] {
        let wanted = Set(ClaudeHookEvent.allCases.map { hookCommand(hookBinary: hookBinary, event: $0) })
        var result = settings
        var hooks = settings[K.hooks] as? Object ?? [:]
        hooks = removingHooks(from: hooks) { isDashboardCommand($0) && !wanted.contains($0) } ?? hooks
        for event in ClaudeHookEvent.allCases {
            let command = hookCommand(hookBinary: hookBinary, event: event)
            var groups = hooks[event.rawValue] as? [Any] ?? []
            guard !commands(in: groups).contains(command) else { continue }
            groups.append([K.hooks: [[K.type: K.commandType, K.command: command, K.timeout: K.hookTimeoutSeconds]]])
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

    /// True for `<any path>/edge-dashboard-hook hook|statusline …`, quoted or not: `hook <Event>`,
    /// `hook claude <Event>` and `hook codex <Event>` alike.
    public static func isDashboardCommand(_ command: String) -> Bool {
        let words = ShellSyntax.leadingWords(of: command, count: 2)
        guard words.count == 2 else { return false }
        return URL(fileURLWithPath: words[0]).lastPathComponent == K.executableName
            && dashboardSubcommands.contains(words[1])
    }

    static func hookCommand(hookBinary: String, event: ClaudeHookEvent) -> String {
        [ShellSyntax.quoted(hookBinary), K.hookSubcommand, event.rawValue].joined(separator: " ")
    }

    static func statusLineCommand(hookBinary: String) -> String {
        [ShellSyntax.quoted(hookBinary), K.statusLineSubcommand].joined(separator: " ")
    }

    // MARK: - Helpers (shared with CodexHooksPatcher: hooks.json has the same event → groups → entries shape)

    /// Returns nil when no entry matched, so untouched settings stay exactly as they were.
    static func removingHooks(from hooks: [String: Any], where shouldRemove: (String) -> Bool) -> [String: Any]? {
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

    private static func removingEntries(from group: Any, where shouldRemove: (String) -> Bool) -> (group: Any?, removed: Bool) {
        guard var object = group as? Object, let entries = object[K.hooks] as? [Any] else { return (group, false) }
        let kept = entries.filter { entry in
            guard let command = (entry as? Object)?[K.command] as? String else { return true }
            return !shouldRemove(command)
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
