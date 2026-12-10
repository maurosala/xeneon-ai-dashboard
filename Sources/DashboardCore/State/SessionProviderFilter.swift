/// The session list filtered to one provider, chosen by tapping its quota card: a second tap on the same card clears
/// it, a tap on another card switches it. View state only (never saved). The top bar, the ticker and the detail's
/// "follow the most urgent" stay on every session, so a request from another provider is still shown.
public enum SessionProviderFilter {
    /// The filter after a tap on `provider`'s card.
    public static func toggled(_ current: Provider?, tapping provider: Provider) -> Provider? {
        current == provider ? nil : provider
    }

    /// The filter still in force: a provider hidden in Settings drops it.
    public static func effective(_ filter: Provider?, visible: Set<Provider>) -> Provider? {
        filter.flatMap { visible.contains($0) ? $0 : nil }
    }

    /// The sessions the list shows, in their order: all of them without a filter.
    public static func sessions(_ sessions: [SessionSnapshot], filter: Provider?) -> [SessionSnapshot] {
        guard let filter else { return sessions }
        return sessions.filter { $0.provider == filter }
    }
}
