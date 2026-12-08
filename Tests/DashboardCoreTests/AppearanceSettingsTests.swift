import Testing
@testable import DashboardCore

@Test func appearanceDefaults() {
    let s = AppearanceSettings.standard
    #expect(s.background == .solid)
    #expect(s.opacity == 0.80)
    #expect(s.isBlurred)
    #expect(s.animation == .live)
}

@Test func opacityIsClamped() {
    #expect(AppearanceSettings(background: .solid, opacity: 0.1, isBlurred: true, animation: .live).opacity == 0.30)
    #expect(AppearanceSettings(background: .solid, opacity: 1.5, isBlurred: true, animation: .live).opacity == 1.00)
    #expect(AppearanceSettings(background: .translucent, opacity: 0.5, isBlurred: false, animation: .still).opacity == 0.5)
}
