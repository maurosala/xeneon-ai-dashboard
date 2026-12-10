/// The state as the console shows it: only the visible providers. A pure filter; hiding never stops collection.
/// Counts are recomputed from the visible sessions. The token chart keeps the visible providers' figures and the
/// total is recomputed. Request texts, activity events and burn rates are kept for the visible providers only (a hidden
/// provider's events stay in the engine's log). `topProjectsToday` holds every project of the day (`DashboardState`);
/// here it is ranked and cut to the top N for the visible providers (`TopProjects`), so the console must show the
/// projected state.
public enum VisibleProjection {
    /// Between the provider and the session id in a `SessionSnapshot.ID`.
    private static let sessionKeySeparator = ":"

    public static func project(_ state: DashboardState, visible: Set<Provider>) -> DashboardState {
        let sessions = state.sessions.filter { visible.contains($0.provider) }
        let daily = state.daily.map { entry in
            DailyTokens(day: entry.day, byProvider: entry.byProvider.filter { visible.contains($0.key) })
        }
        return DashboardState(
            limits: state.limits.filter { visible.contains($0.key) },
            sessions: sessions,
            daily: daily,
            todayTotal: daily.last?.byProvider.values.reduce(0, +) ?? 0,
            topProjectsToday: TopProjects.rank(state.topProjectsToday, visible: visible),
            sessionTokensToday: state.sessionTokensToday.filter { key, _ in
                visible.contains { key.hasPrefix($0.rawValue + sessionKeySeparator) }
            },
            ingestionError: state.ingestionError,
            integrations: state.integrations.filter { visible.contains($0.key) },
            requests: state.requests.filter { visible.contains($0.value.provider) },
            activity: state.activity.filter { visible.contains($0.provider) },
            burn: state.burn.filter { visible.contains($0.key) }
        )
    }
}
