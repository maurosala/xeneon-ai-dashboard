import Foundation

public struct TokenUsage: Codable, Equatable, Sendable {
    public var input: Int
    public var cacheCreation: Int
    public var cacheRead: Int
    public var output: Int
    public var reasoning: Int

    public init(input: Int = 0, cacheCreation: Int = 0, cacheRead: Int = 0, output: Int = 0, reasoning: Int = 0) {
        self.input = input
        self.cacheCreation = cacheCreation
        self.cacheRead = cacheRead
        self.output = output
        self.reasoning = reasoning
    }

    /// Cache reads are excluded; reasoning is already counted inside output.
    public var effectiveTotal: Int { input + cacheCreation + output }
}

public struct UsageRecord: Equatable, Sendable {
    public let id: String
    public let provider: Provider
    public let sessionId: String
    public let project: String
    public let timestamp: Date
    public let tokens: TokenUsage

    public init(id: String, provider: Provider, sessionId: String, project: String, timestamp: Date, tokens: TokenUsage) {
        self.id = id
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.timestamp = timestamp
        self.tokens = tokens
    }
}

public struct DailyTokens: Equatable, Sendable {
    public let day: Date
    public let byProvider: [Provider: Int]

    public init(day: Date, byProvider: [Provider: Int]) {
        self.day = day
        self.byProvider = byProvider
    }
}

public struct ProjectShare: Equatable, Sendable {
    public let project: String
    /// Share of the day's total (of the providers the list was built for), 0...1.
    public let fraction: Double
    /// Effective tokens of the day per provider; lets the list be recomputed for a subset of providers.
    public let tokensByProvider: [Provider: Int]

    public init(project: String, fraction: Double, tokensByProvider: [Provider: Int]) {
        self.project = project
        self.fraction = fraction
        self.tokensByProvider = tokensByProvider
    }

    /// The provider with most of the project's tokens (the first in `Provider` order on a tie); `nil` without any.
    public var topProvider: Provider? {
        Provider.allCases.reduce(nil as Provider?) { best, provider in
            let tokens = tokensByProvider[provider] ?? 0
            guard tokens > 0 else { return best }
            guard let best else { return provider }
            return tokens > (tokensByProvider[best] ?? 0) ? provider : best
        }
    }
}

/// One day of the token chart: each provider's height as a share of the tallest day's total (0...1).
public struct TokenBarHeights: Equatable, Sendable {
    public let claude: Double
    public let codex: Double

    public init(claude: Double, codex: Double) {
        self.claude = claude
        self.codex = codex
    }
}
