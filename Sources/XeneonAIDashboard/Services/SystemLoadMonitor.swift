import Observation
import SwiftUI
import DashboardCore

/// The Mac's CPU and memory for the top bar (`SystemLoadReadout`): read every `AppConstants.systemLoadInterval`
/// (`SystemLoadSampler`) while the window is visible and the displays awake, never otherwise. A pause forgets the
/// previous ticks and the reading, so a reading never spans it.
@MainActor
@Observable
final class SystemLoadMonitor {
    private(set) var load: SystemLoad?

    @ObservationIgnored private var sampler = SystemLoadSampler()
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    @ObservationIgnored private var task: Task<Void, Never>?

    /// A fixed reading that never changes (the `--render-preview` snapshots).
    init(fixed load: SystemLoad? = nil) {
        self.load = load
    }

    func start(presence: DisplayPresence) {
        guard !isRunning else { return }
        isRunning = true
        update(presence)
    }

    func stop() {
        isRunning = false
        pause()
    }

    /// From `AnimationGate.onPresenceChange`.
    func update(_ newPresence: DisplayPresence) {
        presence = newPresence
        if isRunning, presence.isWindowVisible, presence.areDisplaysAwake {
            resume()
        } else {
            pause()
        }
    }

    private func resume() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.read()
                try? await Task.sleep(for: .seconds(AppConstants.systemLoadInterval))
            }
        }
    }

    private func pause() {
        task?.cancel()
        task = nil
        sampler.reset()
        load = nil
    }

    private func read() {
        let next = sampler.sample()
        // The first read after a pause has no CPU yet: the readout stays hidden until the second.
        if next != load { load = next }
    }
}

extension EnvironmentValues {
    /// Set by `DashboardScreen` (and the snapshots); none: the top bar shows no readout.
    @Entry var systemLoadMonitor: SystemLoadMonitor?
}
