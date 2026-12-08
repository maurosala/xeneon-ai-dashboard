/// The state as the console shows it: only the visible providers. A pure filter; hiding never stops collection.
/// Counts are recomputed from the visible sessions. The token chart keeps the visible providers' figures and the
/// total is recomputed. `topProjectsToday` carries no provider, so it cannot be split: it stays while any provider
/// is visible and is empty when none is.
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
            topProjectsToday: visible.isEmpty ? [] : state.topProjectsToday,
            ingestionError: state.ingestionError,
            integrations: state.integrations.filter { visible.contains($0.key) }
        )
    }
}
