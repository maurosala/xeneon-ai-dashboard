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
}

/// Which Antigravity front end ran the conversation, derived from the data dir that holds `transcriptPath`.
/// Never assumed: a missing or foreign path is `unknown`.
public enum AntigravitySurface: String, CaseIterable, Sendable {
    case app
    case cli
    case ide
    case unknown
}
