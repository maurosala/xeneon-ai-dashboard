/// The continuous animations run only when nothing asks for stillness; otherwise they rest at phase 0.
public enum AnimationPolicy {
    public static func isAnimating(windowVisible: Bool, displaysAwake: Bool, reduceMotion: Bool,
                                   style: AnimationStyle) -> Bool {
        windowVisible && displaysAwake && !reduceMotion && style == .live
    }

    /// The 0.2 s event transitions and the arrival glow: off under "Riduci movimento" and with "Statiche", which
    /// stops every movement (Ruling R11). Occlusion and display sleep do not matter: nothing is seen then anyway.
    public static func allowsEventTransitions(reduceMotion: Bool, style: AnimationStyle) -> Bool {
        !reduceMotion && style == .live
    }
}
