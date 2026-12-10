/// Words of a session title (English UI) when the provider gave no name and there is no project folder.
public enum SessionTitleCopy {
    /// Followed by the last `fallbackIdDigits` hex digits of the session id, dashes removed: "Conversation 8b9c0d".
    public static let fallbackPrefix = "Conversation"
    public static let fallbackIdDigits = 6
}
