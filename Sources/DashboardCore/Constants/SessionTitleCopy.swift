/// Words of a session title (Italian UI) when the provider gave no name and there is no project folder.
public enum SessionTitleCopy {
    /// Followed by the last `fallbackIdDigits` hex digits of the session id, dashes removed: "Conversazione 8b9c0d".
    public static let fallbackPrefix = "Conversazione"
    public static let fallbackIdDigits = 6
}
