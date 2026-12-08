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
/// `hook claude <Event>` or `hook codex <Event>`.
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

    /// The bytes the hook prints on stdout: `{}` only for Codex `Stop` and `SubagentStop`.
    public var responseBody: Data {
        guard provider == .codex, CodexHookEvent(rawValue: event)?.printsEmptyJSON == true else { return Data() }
        return Data(HookRelayKeys.emptyResponse.utf8)
    }
}
