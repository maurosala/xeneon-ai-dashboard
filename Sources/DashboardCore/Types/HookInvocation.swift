import Foundation

/// Codex hook events the dashboard listens to. Raw values are Codex's event names. `setup` installs one hook
/// entry per case, so this list is the single source of truth.
public enum CodexHookEvent: String, CaseIterable, Sendable {
    case sessionStart = "SessionStart"
    case sessionEnd = "SessionEnd"
    case userPromptSubmit = "UserPromptSubmit"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case permissionRequest = "PermissionRequest"
    case stop = "Stop"
    case interrupt = "Interrupt"
    case subagentStart = "SubagentStart"
    case subagentStop = "SubagentStop"

    /// Codex expects a JSON object on stdout from these events; the others print nothing.
    var printsEmptyJSON: Bool {
        self == .stop || self == .subagentStop
    }
}

/// What the `hook` subcommand was asked to relay: `hook <Event>` (Claude, legacy form),
/// `hook claude <Event>`, `hook codex <Event>` or `hook antigravity <Event>`.
public struct HookInvocation: Equatable, Sendable {
    public let provider: Provider
    public let event: String

    public init(provider: Provider, event: String) {
        self.provider = provider
        self.event = event
    }

    /// `arguments` start at the `hook` subcommand. Nil when there is no event name.
    public static func parse(_ arguments: [String]) -> HookInvocation? {
        let rest = arguments.dropFirst()
        guard let first = rest.first else { return nil }
        if let provider = HookRelayKeys.providerArguments[first] {
            guard let event = rest.dropFirst().first else { return nil }
            return HookInvocation(provider: provider, event: event)
        }
        return HookInvocation(provider: .claude, event: first)
    }

    /// What to print when `arguments` do not parse: Antigravity still gets its empty object (`hook antigravity`
    /// without an event name), every other caller gets nothing.
    public static func fallbackResponseBody(for arguments: [String]) -> Data {
        guard arguments.dropFirst().first == HookRelayKeys.antigravityArgument else { return Data() }
        return Data(AntigravityHooksKeys.emptyResponse.utf8)
    }

    /// The bytes the hook prints on stdout:
    /// - Antigravity: `{"decision":"allow"}` for `PreToolUse` (the relay never blocks a tool), `{}` for every other
    ///   event name, known or not;
    /// - Codex: `{}` only for `Stop` and `SubagentStop`;
    /// - Claude: nothing.
    public var responseBody: Data {
        switch provider {
        case .antigravity:
            let isPreToolUse = AntigravityHookEvent(rawValue: event) == .preToolUse
            return Data((isPreToolUse ? AntigravityHooksKeys.allowResponse : AntigravityHooksKeys.emptyResponse).utf8)
        case .codex:
            guard CodexHookEvent(rawValue: event)?.printsEmptyJSON == true else { return Data() }
            return Data(HookRelayKeys.emptyResponse.utf8)
        case .claude:
            return Data()
        }
    }
}
