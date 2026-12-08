import Foundation

/// The `claude agents` mapping table (Global Constraints). A background `state` wins over `status`; an unknown or
/// missing value, or a wait for something unknown, is `.unknown`.
enum ClaudeAgentsMapping {
    static func state(of entry: ClaudeAgentEntry, at now: Date) -> SessionState {
        if let state = entry.state { return taskState(state, at: now) }
        switch entry.status {
        case .busy: return .working(since: now)
        case .idle: return .idle(since: now)
        case .waiting: return entry.waitingFor.flatMap(waitReason).map { .waiting($0, since: now) } ?? .unknown(since: now)
        case .unknown, nil: return .unknown(since: now)
        }
    }

    private static func taskState(_ state: ClaudeAgentTaskState, at now: Date) -> SessionState {
        switch state {
        case .working: .working(since: now)
        case .blocked: .waiting(.permission, since: now)
        case .done: .ready(since: now)
        case .failed: .failed(since: now)
        case .stopped: .idle(since: now)
        case .unknown: .unknown(since: now)
        }
    }

    /// "Awaiting approval": permission prompt, worker request (permission), sandbox request (sandbox).
    /// "Awaiting answer": input needed (question), dialog open (dialog).
    private static func waitReason(_ waitingFor: ClaudeAgentWaitingFor) -> WaitReason? {
        switch waitingFor {
        case .permissionPrompt, .workerRequest: .permission
        case .sandboxRequest: .sandbox
        case .inputNeeded: .question
        case .dialogOpen: .dialog
        case .unknown: nil
        }
    }
}
