/// The window a quota card shows in its ring, and a group row in its bar. Pure.
///
/// The selected window when it has a reading (official, estimated or reset since observed); otherwise the other
/// window when that one has; otherwise the selected one. An account with a weekly limit only, on a card set to 5H,
/// shows the weekly window rather than an empty ring. Only what is shown changes: the saved preference
/// (`ConsolePreferences.selectedLimit`) never does.
public enum QuotaWindowChoice {
    public static func shown(selected: LimitWindowKind, display: ProviderLimitDisplay) -> LimitWindowKind {
        shown(selected: selected, window: display.window)
    }

    public static func shown(selected: LimitWindowKind, group: QuotaGroupDisplay) -> LimitWindowKind {
        shown(selected: selected, window: group.window)
    }

    private static func shown(selected: LimitWindowKind, window: (LimitWindowKind) -> LimitDisplay) -> LimitWindowKind {
        if window(selected).hasReading { return selected }
        return window(selected.other).hasReading ? selected.other : selected
    }
}
