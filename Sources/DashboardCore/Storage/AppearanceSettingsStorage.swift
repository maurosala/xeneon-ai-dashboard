import Foundation

/// Reads and writes `AppearanceSettings` in UserDefaults under `AppearanceKeys`. A missing or unreadable value
/// gives its default; the opacity is clamped by `AppearanceSettings`.
public struct AppearanceSettingsStorage {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> AppearanceSettings {
        AppearanceSettings(
            background: defaults.string(forKey: AppearanceKeys.background).flatMap(BackgroundStyle.init(rawValue:))
                ?? AppearanceDefaults.background,
            opacity: storedOpacity ?? AppearanceDefaults.opacity,
            isBlurred: defaults.object(forKey: AppearanceKeys.blur) == nil
                ? AppearanceDefaults.isBlurred : defaults.bool(forKey: AppearanceKeys.blur),
            animation: defaults.string(forKey: AppearanceKeys.animation).flatMap(AnimationStyle.init(rawValue:))
                ?? AppearanceDefaults.animation
        )
    }

    public func save(_ settings: AppearanceSettings) {
        defaults.set(settings.background.rawValue, forKey: AppearanceKeys.background)
        defaults.set(settings.opacity, forKey: AppearanceKeys.opacity)
        defaults.set(settings.isBlurred, forKey: AppearanceKeys.blur)
        defaults.set(settings.animation.rawValue, forKey: AppearanceKeys.animation)
    }

    /// A number, or a string holding one (`defaults write` without a type); anything else is `nil`.
    private var storedOpacity: Double? {
        switch defaults.object(forKey: AppearanceKeys.opacity) {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text)
        default: nil
        }
    }
}
