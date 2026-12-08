import Testing
@testable import DashboardCore

@Test func appearanceDefaults() {
    let s = AppearanceSettings.standard
    #expect(s.background == .solid)
    #expect(s.opacity == 0.80)
    #expect(s.isBlurred)
    #expect(s.animation == .live)
    #expect(AppearanceDefaults.opacityRange == 0.30...1.00)
}

@Test func opacityIsClamped() {
    #expect(AppearanceSettings(background: .solid, opacity: 0.1, isBlurred: true, animation: .live).opacity == 0.30)
    #expect(AppearanceSettings(background: .solid, opacity: 1.5, isBlurred: true, animation: .live).opacity == 1.00)
    #expect(AppearanceSettings(background: .translucent, opacity: 0.5, isBlurred: false, animation: .still).opacity == 0.5)
}

@Test func nonFiniteOpacityFallsBackToDefault() {
    for value in [Double.nan, .infinity, -.infinity] {
        let s = AppearanceSettings(background: .translucent, opacity: value, isBlurred: true, animation: .live)
        #expect(s.opacity == AppearanceDefaults.opacity)
    }
}

@Test func baseFillIsOpaqueUnlessTranslucent() {
    let solid = AppearanceSettings(background: .solid, opacity: 0.4, isBlurred: true, animation: .live)
    let translucent = AppearanceSettings(background: .translucent, opacity: 0.4, isBlurred: true, animation: .live)
    #expect(!solid.isTranslucent)
    #expect(solid.baseFillOpacity == 1)
    #expect(translucent.isTranslucent)
    #expect(translucent.baseFillOpacity == 0.4)
}

@Test func blurOnlyWhenTranslucent() {
    #expect(!AppearanceSettings(background: .solid, opacity: 0.8, isBlurred: true, animation: .live).showsBlur)
    #expect(!AppearanceSettings(background: .translucent, opacity: 0.8, isBlurred: false, animation: .live).showsBlur)
    #expect(AppearanceSettings(background: .translucent, opacity: 0.8, isBlurred: true, animation: .live).showsBlur)
}
