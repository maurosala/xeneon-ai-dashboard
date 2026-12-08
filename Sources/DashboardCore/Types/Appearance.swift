public enum BackgroundStyle: String, CaseIterable, Sendable {
    case solid, translucent
}

public enum AnimationStyle: String, CaseIterable, Sendable {
    case live, still
}

public struct AppearanceSettings: Equatable, Sendable {
    public let background: BackgroundStyle
    /// Within `AppearanceDefaults.opacityRange`; a non-finite value becomes `AppearanceDefaults.opacity`.
    public let opacity: Double
    public let isBlurred: Bool
    public let animation: AnimationStyle

    public init(background: BackgroundStyle, opacity: Double, isBlurred: Bool, animation: AnimationStyle) {
        let range = AppearanceDefaults.opacityRange
        self.background = background
        self.opacity = opacity.isFinite ? min(max(opacity, range.lowerBound), range.upperBound) : AppearanceDefaults.opacity
        self.isBlurred = isBlurred
        self.animation = animation
    }

    public static let standard = AppearanceSettings(
        background: AppearanceDefaults.background, opacity: AppearanceDefaults.opacity,
        isBlurred: AppearanceDefaults.isBlurred, animation: AppearanceDefaults.animation
    )

    public var isTranslucent: Bool { background == .translucent }

    /// Translucent without blur: the base fill never goes below `AppearanceDefaults.unblurredMinimumOpacity`.
    public var hasReadabilityFloor: Bool { isTranslucent && !isBlurred }

    /// Opacity of the HUD base fill: fully opaque when solid; the chosen opacity when translucent, raised to
    /// `AppearanceDefaults.unblurredMinimumOpacity` when blur is off so the text stays readable.
    public var effectiveBaseFillOpacity: Double {
        guard isTranslucent else { return AppearanceDefaults.solidOpacity }
        return hasReadabilityFloor ? max(opacity, AppearanceDefaults.unblurredMinimumOpacity) : opacity
    }

    /// The desktop behind the window is blurred only when the background is translucent and blur is on.
    public var showsBlur: Bool { isTranslucent && isBlurred }

    /// What the window shows: solid while macOS "Riduci trasparenza" is on, otherwise the settings as chosen. The
    /// chosen opacity and blur are kept, so turning the option off restores them.
    public func adapted(reduceTransparency: Bool) -> AppearanceSettings {
        guard reduceTransparency, isTranslucent else { return self }
        return AppearanceSettings(background: .solid, opacity: opacity, isBlurred: isBlurred, animation: animation)
    }
}
