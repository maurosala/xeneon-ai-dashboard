/// A service that reads one provider's quotas and hands each outcome on (`CodexQuotaService`,
/// `AntigravityQuotaService`); what the app's poller drives.
public protocol ProviderQuotaService: Actor {
    /// One read; returns once its outcome was applied. A call during a read joins it.
    func readNow() async
    /// Displays asleep: nothing of the service is left running once it returns.
    func suspend() async
    /// Quitting: nothing is read or applied afterwards.
    func shutDown() async
    /// Consecutive failed reads, for the backoff.
    var failures: Int { get }
}
