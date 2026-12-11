/// Which quota window the quota cards show in their ring.
public enum LimitWindowKind: String, Codable, CaseIterable, Sendable {
    case fiveHour
    case weekly

    /// The window the cards show in their secondary row; the ⇄ of the ACCOUNT QUOTA line selects it.
    public var other: LimitWindowKind {
        switch self {
        case .fiveHour: .weekly
        case .weekly: .fiveHour
        }
    }
}

/// What the user chose for the console: which providers are shown, which quota window the cards show and whether
/// the detail supervises automatically. Hiding a provider only filters the display (`VisibleProjection`); collection
/// keeps running.
public struct ConsolePreferences: Equatable, Sendable {
    public var visibleProviders: Set<Provider>
    /// The window every card shows in its ring; a card with a reading for the other one only shows that one
    /// (`QuotaWindowChoice`).
    public var selectedLimit: LimitWindowKind
    /// "Follow the most urgent session automatically": on, the detail starts in AUTO; off, it starts on the overview
    /// and AUTO never turns on by itself (`DetailSelection`).
    public var supervisionEnabled: Bool

    public static let defaultLimit: LimitWindowKind = .fiveHour
    public static let defaultSupervisionEnabled = true

    public init(
        visibleProviders: Set<Provider> = Set(Provider.allCases),
        selectedLimit: LimitWindowKind = defaultLimit,
        supervisionEnabled: Bool = defaultSupervisionEnabled
    ) {
        self.visibleProviders = visibleProviders
        self.selectedLimit = selectedLimit
        self.supervisionEnabled = supervisionEnabled
    }
}
