/// The "top projects" list for a set of providers.
public enum TopProjects {
    /// Keeps only `visible` providers' tokens, drops projects left with none, recomputes fractions over the visible
    /// day total, sorts by tokens descending then name ascending and cuts to `limit`.
    public static func rank(
        _ shares: [ProjectShare], visible: Set<Provider>, limit: Int = AppConstants.topProjectsCount
    ) -> [ProjectShare] {
        let filtered = shares.map { share in
            (project: share.project, tokens: share.tokensByProvider.filter { visible.contains($0.key) && $0.value > 0 })
        }
        .map { (project: $0.project, tokens: $0.tokens, total: $0.tokens.values.reduce(0, +)) }
        .filter { $0.total > 0 }
        let dayTotal = filtered.reduce(0) { $0 + $1.total }
        return filtered
            .sorted { $0.total != $1.total ? $0.total > $1.total : $0.project < $1.project }
            .prefix(max(limit, 0))
            .map { ProjectShare(project: $0.project, fraction: Double($0.total) / Double(dayTotal), tokensByProvider: $0.tokens) }
    }
}
