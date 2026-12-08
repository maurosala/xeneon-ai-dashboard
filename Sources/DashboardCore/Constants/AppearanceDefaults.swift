/// Default appearance (spec "Pannello Impostazioni"): solid background, 80% opacity when translucent, blur on,
/// live animations.
public enum AppearanceDefaults {
    /// Opacity of the HUD base fill when the background is translucent.
    public static let opacityRange: ClosedRange<Double> = 0.30...1.00
    public static let background: BackgroundStyle = .solid
    public static let opacity: Double = 0.80
    public static let isBlurred = true
    public static let animation: AnimationStyle = .live
    /// Base fill opacity of the solid background.
    public static let solidOpacity: Double = 1
    /// Lowest base fill opacity when translucent without blur: below it, text over a bright desktop drops to
    /// about 2:1 contrast. With blur the desktop is darkened and the chosen opacity is used as is.
    public static let unblurredMinimumOpacity: Double = 0.60
}

/// UserDefaults keys of the appearance settings.
public enum AppearanceKeys {
    public static let background = "appearanceBackground"
    public static let opacity = "appearanceOpacity"
    public static let blur = "appearanceBlur"
    public static let animation = "appearanceAnimation"
}
