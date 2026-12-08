import Foundation

/// Pure edits of a Claude Code `settings.json` object: adds the dashboard hooks and wraps the status line,
/// never altering foreign entries. File I/O (backup, saving the original status line) lives in `ClaudeSettingsInstaller`.
public enum ClaudeSettingsPatcher {
    private typealias K = ClaudeIntegrationKeys
    private typealias Object = [String: Any]

    /// Appends one hook group per `ClaudeHookEvent` (skipped if our command is already there) and replaces
    /// `statusLine` with the wrapper. Save the original `statusLine` before writing the result.
    public static func install(into settings: [String: Any], hookBinary: String) -> [String: Any] {
        var result = settings
        var hooks = settings[K.hooks] as? Object ?? [:]
        for event in ClaudeHookEvent.allCases {
            let command = hookCommand(hookBinary: hookBinary, event: event)
            var groups = hooks[event.rawValue] as? [Any] ?? []
            guard !commands(in: groups).contains(command) else { continue }
            groups.append([K.hooks: [[K.type: K.commandType, K.command: command, K.timeout: K.hookTimeoutSeconds]]])
            hooks[event.rawValue] = groups
        }
        result[K.hooks] = hooks
        if !isWrapperStatusLine(settings[K.statusLine], hookBinary: hookBinary) {
            result[K.statusLine] = wrapperStatusLine(hookBinary: hookBinary, replacing: settings[K.statusLine] as? Object)
        }
        return result
    }

    /// Removes every hook entry whose command starts with our quoted binary (dropping groups, event lists and
    /// `hooks` only when that removal empties them) and puts back `originalStatusLine` (nil removes the key)
    /// if the current status line is our wrapper.
    public static func uninstall(from settings: [String: Any], hookBinary: String, originalStatusLine: Any?) -> [String: Any] {
        var result = settings
        if let hooks = settings[K.hooks] as? Object, let cleaned = removingOurHooks(from: hooks, hookBinary: hookBinary) {
            result[K.hooks] = cleaned.isEmpty ? nil : cleaned
        }
        if isWrapperStatusLine(settings[K.statusLine], hookBinary: hookBinary) {
            result[K.statusLine] = originalStatusLine
        }
        return result
    }

    public static func isWrapperStatusLine(_ value: Any?, hookBinary: String) -> Bool {
        guard let command = (value as? Object)?[K.command] as? String else { return false }
        return isOurs(command, hookBinary: hookBinary)
    }

    static func hookCommand(hookBinary: String, event: ClaudeHookEvent) -> String {
        [shellQuoted(hookBinary), K.hookSubcommand, event.rawValue].joined(separator: " ")
    }

    static func statusLineCommand(hookBinary: String) -> String {
        [shellQuoted(hookBinary), K.statusLineSubcommand].joined(separator: " ")
    }

    // MARK: - Helpers

    private static func wrapperStatusLine(hookBinary: String, replacing original: Object?) -> Object {
        var wrapper: Object = [K.type: K.commandType, K.command: statusLineCommand(hookBinary: hookBinary)]
        wrapper[K.padding] = original?[K.padding]
        return wrapper
    }

    /// Returns nil when nothing of ours was found, so untouched settings stay byte-for-byte equivalent.
    private static func removingOurHooks(from hooks: Object, hookBinary: String) -> Object? {
        var result = hooks
        var removedAny = false
        for (event, value) in hooks {
            guard let groups = value as? [Any] else { continue }
            var kept: [Any] = []
            var removedHere = false
            for group in groups {
                let stripped = removingOurEntries(from: group, hookBinary: hookBinary)
                removedHere = removedHere || stripped.removed
                if let remaining = stripped.group { kept.append(remaining) }
            }
            guard removedHere else { continue }
            removedAny = true
            result[event] = kept.isEmpty ? nil : kept
        }
        return removedAny ? result : nil
    }

    private static func removingOurEntries(from group: Any, hookBinary: String) -> (group: Any?, removed: Bool) {
        guard var object = group as? Object, let entries = object[K.hooks] as? [Any] else { return (group, false) }
        let kept = entries.filter { entry in
            guard let command = (entry as? Object)?[K.command] as? String else { return true }
            return !isOurs(command, hookBinary: hookBinary)
        }
        guard kept.count != entries.count else { return (group, false) }
        guard !kept.isEmpty else { return (nil, true) }
        object[K.hooks] = kept
        return (object, true)
    }

    private static func commands(in groups: [Any]) -> [String] {
        groups.flatMap { group -> [String] in
            let entries = (group as? Object)?[K.hooks] as? [Any] ?? []
            return entries.compactMap { ($0 as? Object)?[K.command] as? String }
        }
    }

    private static func isOurs(_ command: String, hookBinary: String) -> Bool {
        command.hasPrefix(shellQuoted(hookBinary) + " ")
    }

    private static func shellQuoted(_ value: String) -> String {
        K.shellQuote + value.replacingOccurrences(of: K.shellQuote, with: K.shellEscapedQuote) + K.shellQuote
    }
}
