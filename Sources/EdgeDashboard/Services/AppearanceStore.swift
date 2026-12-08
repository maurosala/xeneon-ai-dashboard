import Foundation
import DashboardCore

/// The appearance settings shown in the settings window, saved in UserDefaults (`AppearanceSettingsStorage`).
/// Every change is saved and handed to `onChange`, which applies it to the dashboard window and the animations.
@MainActor
@Observable
final class AppearanceStore {
    private(set) var settings: AppearanceSettings {
        didSet {
            guard settings != oldValue else { return }
            storage.save(settings)
            onChange?(settings)
        }
    }

    @ObservationIgnored var onChange: ((AppearanceSettings) -> Void)?
    @ObservationIgnored private let storage: AppearanceSettingsStorage

    init(storage: AppearanceSettingsStorage = AppearanceSettingsStorage(defaults: .standard)) {
        self.storage = storage
        settings = storage.load()
    }

    // One property per control of the settings window.

    var background: BackgroundStyle {
        get { settings.background }
        set { update(background: newValue) }
    }

    var opacity: Double {
        get { settings.opacity }
        set { update(opacity: newValue) }
    }

    var isBlurred: Bool {
        get { settings.isBlurred }
        set { update(isBlurred: newValue) }
    }

    var animation: AnimationStyle {
        get { settings.animation }
        set { update(animation: newValue) }
    }

    /// Whether the opacity is already at its maximum ("Opacità piena" has nothing to do).
    var isFullyOpaque: Bool { settings.opacity >= AppearanceDefaults.opacityRange.upperBound }

    /// "Opacità piena": the opacity to its maximum (100%).
    func setFullOpacity() {
        update(opacity: AppearanceDefaults.opacityRange.upperBound)
    }

    private func update(
        background: BackgroundStyle? = nil, opacity: Double? = nil, isBlurred: Bool? = nil,
        animation: AnimationStyle? = nil
    ) {
        settings = AppearanceSettings(
            background: background ?? settings.background, opacity: opacity ?? settings.opacity,
            isBlurred: isBlurred ?? settings.isBlurred, animation: animation ?? settings.animation
        )
    }
}
