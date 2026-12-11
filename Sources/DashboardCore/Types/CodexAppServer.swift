import Foundation

/// A JSON-RPC id keeps its type: a number stays a number, a string a string.
public enum JSONRPCID: Hashable, Sendable, Codable {
    case number(Int64)
    case string(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int64.self) {
            self = .number(number)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let number): try container.encode(number)
        case .string(let string): try container.encode(string)
        }
    }
}

/// One line of the app-server's stdout. `params` and `result` are the raw JSON bytes of that member.
public enum CodexAppServerMessage: Equatable, Sendable {
    case response(id: JSONRPCID, result: Data)
    case error(id: JSONRPCID?, code: Int, message: String)
    case notification(method: String, params: Data)
    case serverRequest(id: JSONRPCID, method: String, params: Data)
}

/// Which account the server is signed in with (`account/read`).
public enum CodexAccountState: Equatable, Sendable {
    case chatgpt(plan: String)
    case apiKey
    /// Another account type (Bedrock, GCP, ...): carries its `type`.
    case otherProvider(String)
    case signedOut
}

public struct CodexRateLimitWindow: Equatable, Sendable {
    public let usedPercent: Int
    public let windowMinutes: Int?
    public let resetsAt: Date?

    public init(usedPercent: Int, windowMinutes: Int?, resetsAt: Date?) {
        self.usedPercent = usedPercent
        self.windowMinutes = windowMinutes
        self.resetsAt = resetsAt
    }
}

public struct CodexRateLimitsSnapshot: Equatable, Sendable {
    public let primary: CodexRateLimitWindow?
    public let secondary: CodexRateLimitWindow?
    public let limitReached: Bool

    public init(primary: CodexRateLimitWindow?, secondary: CodexRateLimitWindow?, limitReached: Bool = false) {
        self.primary = primary
        self.secondary = secondary
        self.limitReached = limitReached
    }

    /// A sparse update over this snapshot: its non-nil windows replace, the others keep the previous value.
    public func merging(_ update: CodexRateLimitsSnapshot) -> CodexRateLimitsSnapshot {
        CodexRateLimitsSnapshot(
            primary: update.primary ?? primary, secondary: update.secondary ?? secondary, limitReached: update.limitReached
        )
    }

    /// The reading of this snapshot: windows of 300 min are the five-hour one, of 10080 min the weekly one. Other
    /// durations and windows missing duration or reset are dropped; `nil` when neither maps. A kind with no window of
    /// its duration at all (not one present but unreadable) is not offered by the plan (`windowsNotOffered`).
    public func providerLimits(observedAt: Date) -> ProviderLimits? {
        let windows = [primary, secondary].compactMap { $0 }
        let fiveHour = windows.lazy.compactMap { Self.limitWindow($0, minutes: CodexRolloutKeys.fiveHourWindowMinutes) }.first
        let weekly = windows.lazy.compactMap { Self.limitWindow($0, minutes: CodexRolloutKeys.weeklyWindowMinutes) }.first
        guard fiveHour != nil || weekly != nil else { return nil }
        let durations: [(LimitWindowKind, Int)] = [
            (.fiveHour, CodexRolloutKeys.fiveHourWindowMinutes), (.weekly, CodexRolloutKeys.weeklyWindowMinutes),
        ]
        let notOffered = durations.filter { _, minutes in !windows.contains { $0.windowMinutes == minutes } }.map(\.0)
        return ProviderLimits(
            provider: .codex, fiveHour: fiveHour, weekly: weekly, observedAt: observedAt, source: .codexAppServer,
            windowsNotOffered: notOffered.isEmpty ? nil : notOffered
        )
    }

    private static func limitWindow(_ window: CodexRateLimitWindow, minutes: Int) -> LimitWindow? {
        guard window.windowMinutes == minutes, let resetsAt = window.resetsAt else { return nil }
        return LimitWindow(usedPercent: Double(window.usedPercent), windowMinutes: minutes, resetsAt: resetsAt)
    }
}

/// A Codex thread's name (`thread/read` result, `thread/name/updated` notification); `nil` when it has none. The hook
/// `session_id` is the thread id.
public struct CodexThreadName: Equatable, Sendable {
    public let threadId: String
    public let name: String?

    public init(threadId: String, name: String?) {
        self.threadId = threadId
        self.name = name
    }
}
