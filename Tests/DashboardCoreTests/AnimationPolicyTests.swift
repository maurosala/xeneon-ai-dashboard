import Testing
@testable import DashboardCore

@Test func animatesOnlyWhenEverythingAllows() {
    func run(_ visible: Bool = true, _ awake: Bool = true, _ reduce: Bool = false,
             _ style: AnimationStyle = .live) -> Bool {
        AnimationPolicy.isAnimating(windowVisible: visible, displaysAwake: awake, reduceMotion: reduce, style: style)
    }
    #expect(run())
    #expect(!run(false))
    #expect(!run(true, false))
    #expect(!run(true, true, true))
    #expect(!run(true, true, false, .still))
}
