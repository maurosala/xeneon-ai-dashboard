public enum BackgroundStyle: String, CaseIterable, Sendable {
    case solid, translucent
}

public enum AnimationStyle: String, CaseIterable, Sendable {
    case live, still
}

public struct AppearanceSettings: Equatable, Sendable {
    public static let opacityRange: ClosedRange<Double> = 0.30...1.00

    public let background: BackgroundStyle
    public let opacity: Double
    public let isBlurred: Bool
    public let animation: AnimationStyle

    public init(background: BackgroundStyle, opacity: Double, isBlurred: Bool, animation: AnimationStyle) {
        self.background = background
        self.opacity = min(max(opacity, Self.opacityRange.lowerBound), Self.opacityRange.upperBound)
        self.isBlurred = isBlurred
        self.animation = animation
    }

    public static let standard = AppearanceSettings(background: .solid, opacity: 0.80, isBlurred: true, animation: .live)
}
