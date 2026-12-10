/// UserDefaults keys of the console preferences.
public enum ConsolePreferencesKeys {
    public static let visibleProviders = "visibleProviders"
    public static let selectedLimit = "selectedLimit"
    /// Whether the sessions zone's "Inactive and ended" group is open (collapsed by default).
    public static let inactiveGroupExpanded = "inactiveGroupExpanded"
    /// Whether the sessions column's "Recent activity" stream is open, once the user chose it where the stream opens
    /// by default (the wide layout with room for it); unset until then.
    public static let activityExpanded = "activityExpanded"
    /// Whether the detail's "Technical" section (process, folder, liveness) is open (collapsed by default).
    public static let technicalExpanded = "technicalExpanded"
    /// Whether the detail follows the most urgent session automatically (AUTO; on by default).
    public static let supervisionEnabled = "supervisionEnabled"
}
