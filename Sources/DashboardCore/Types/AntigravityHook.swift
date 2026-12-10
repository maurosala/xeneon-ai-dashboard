import Foundation

/// Antigravity hook events (docs [AG7]). Raw values are Antigravity's event names. `setup` installs one hook entry
/// per case, so this list is the single source of truth.
public enum AntigravityHookEvent: String, CaseIterable, Sendable {
    case sessionStart = "SessionStart"
    case preInvocation = "PreInvocation"
    case postInvocation = "PostInvocation"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case stop = "Stop"

    /// The one line (newline excluded) answered to this event: `{"decision":"allow"}` for `PreToolUse` (the relay
    /// never blocks a tool), `{}` otherwise. The relay prints it, and so does the hook command's guard once the binary
    /// is gone (Ruling F-1): one source for both.
    var responseLine: String {
        self == .preToolUse ? AntigravityHooksKeys.allowResponseLine : AntigravityHooksKeys.emptyResponseLine
    }

    /// The bytes the relay prints for the event named `name`: an unknown name gets the empty object.
    static func response(forEventNamed name: String?) -> Data {
        let line = name.flatMap(Self.init(rawValue:))?.responseLine ?? AntigravityHooksKeys.emptyResponseLine
        return Data((line + AntigravityHooksKeys.responseLineEnd).utf8)
    }
}

/// Which Antigravity front end ran the conversation, derived from the data dir that holds `transcriptPath`.
/// Never assumed: a missing or foreign path is `unknown`.
public enum AntigravitySurface: String, CaseIterable, Sendable {
    case app
    case cli
    case ide
    case unknown
}
