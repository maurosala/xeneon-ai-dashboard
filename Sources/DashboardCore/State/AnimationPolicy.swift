/// The clock runs only when nothing asks for stillness; otherwise it stays at phase 0.
public enum AnimationPolicy {
    public static func isAnimating(windowVisible: Bool, displaysAwake: Bool, reduceMotion: Bool,
                                   style: AnimationStyle) -> Bool {
        windowVisible && displaysAwake && !reduceMotion && style == .live
    }
}
