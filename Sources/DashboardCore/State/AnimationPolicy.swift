/// The continuous animations run only when nothing asks for stillness; otherwise they rest at phase 0.
public enum AnimationPolicy {
    public static func isAnimating(windowVisible: Bool, displaysAwake: Bool, reduceMotion: Bool,
                                   style: AnimationStyle) -> Bool {
        windowVisible && displaysAwake && !reduceMotion && style == .live
    }
}
