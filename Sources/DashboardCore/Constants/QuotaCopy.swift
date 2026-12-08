/// Words of the quota freshness line (Italian UI): "letta alle 15:47", "ultimo dato: ieri 23:59".
public enum QuotaCopy {
    /// Before the time of a reading taken today.
    public static let readAt = "letta alle"
    /// Before the day and time of a reading taken before today.
    public static let lastData = "ultimo dato:"
    public static let yesterday = "ieri"
}
