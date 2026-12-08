/// Which quota window a provider card shows.
public enum LimitWindowKind: String, CaseIterable, Sendable {
    case fiveHour
    case weekly

    /// The window a card shows in its secondary row; tapping that row selects it.
    public var other: LimitWindowKind {
        switch self {
        case .fiveHour: .weekly
        case .weekly: .fiveHour
        }
    }
}

/// What the user chose for the console: which providers are shown and which quota window each card shows.
/// Hiding a provider only filters the display (`VisibleProjection`); collection keeps running.
public struct ConsolePreferences: Equatable, Sendable {
    public var visibleProviders: Set<Provider>
    /// A provider without an entry shows `ConsolePreferences.defaultLimit`.
    public var selectedLimit: [Provider: LimitWindowKind]

    public static let defaultLimit: LimitWindowKind = .fiveHour

    public init(
        visibleProviders: Set<Provider> = Set(Provider.allCases),
        selectedLimit: [Provider: LimitWindowKind] = [:]
    ) {
        self.visibleProviders = visibleProviders
        self.selectedLimit = selectedLimit
    }

    public func limit(for provider: Provider) -> LimitWindowKind {
        selectedLimit[provider] ?? Self.defaultLimit
    }
}
