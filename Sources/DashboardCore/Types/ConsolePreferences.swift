/// Which quota window a provider card shows.
public enum LimitWindowKind: String, CaseIterable, Sendable {
    case fiveHour
    case weekly

    /// The window a card shows in its secondary row; its ⇄ selects it.
    public var other: LimitWindowKind {
        switch self {
        case .fiveHour: .weekly
        case .weekly: .fiveHour
        }
    }
}

/// What the user chose for the console: which providers are shown, which quota window each card shows and whether
/// the detail supervises automatically. Hiding a provider only filters the display (`VisibleProjection`); collection
/// keeps running.
public struct ConsolePreferences: Equatable, Sendable {
    public var visibleProviders: Set<Provider>
    /// A provider without an entry shows `ConsolePreferences.defaultLimit`.
    public var selectedLimit: [Provider: LimitWindowKind]
    /// "Follow the most urgent session automatically": on, the detail starts in AUTO; off, it starts on the overview
    /// and AUTO never turns on by itself (`DetailSelection`).
    public var supervisionEnabled: Bool

    public static let defaultLimit: LimitWindowKind = .fiveHour
    public static let defaultSupervisionEnabled = true

    public init(
        visibleProviders: Set<Provider> = Set(Provider.allCases),
        selectedLimit: [Provider: LimitWindowKind] = [:],
        supervisionEnabled: Bool = defaultSupervisionEnabled
    ) {
        self.visibleProviders = visibleProviders
        self.selectedLimit = selectedLimit
        self.supervisionEnabled = supervisionEnabled
    }

    public func limit(for provider: Provider) -> LimitWindowKind {
        selectedLimit[provider] ?? Self.defaultLimit
    }
}
