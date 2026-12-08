/// The state as the console shows it: only the visible providers. A pure filter; hiding never stops collection.
/// Counts are recomputed from the visible sessions. The token chart keeps the visible providers' figures and the
/// total is recomputed. `topProjectsToday` holds every project of the day (`DashboardState`); here it is ranked and
/// cut to the top N for the visible providers (`TopProjects`), so the console must show the projected state.
public enum VisibleProjection {
    public static func project(_ state: DashboardState, visible: Set<Provider>) -> DashboardState {
        let sessions = state.sessions.filter { visible.contains($0.provider) }
        let daily = state.daily.map { entry in
            DailyTokens(day: entry.day, byProvider: entry.byProvider.filter { visible.contains($0.key) })
        }
        return DashboardState(
            limits: state.limits.filter { visible.contains($0.key) },
            sessions: sessions,
            waitingCount: sessions.filter(\.state.isWaiting).count,
            workingCount: sessions.filter(\.state.isWorking).count,
            readyCount: sessions.filter(\.state.isReady).count,
            daily: daily,
            todayTotal: daily.last?.byProvider.values.reduce(0, +) ?? 0,
            topProjectsToday: TopProjects.rank(state.topProjectsToday, visible: visible),
            ingestionError: state.ingestionError,
            integrations: state.integrations.filter { visible.contains($0.key) }
        )
    }
}
