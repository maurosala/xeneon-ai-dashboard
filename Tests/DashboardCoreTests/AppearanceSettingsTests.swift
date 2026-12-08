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
    #expect(solid.effectiveBaseFillOpacity == 1)
    #expect(translucent.isTranslucent)
    #expect(translucent.effectiveBaseFillOpacity == 0.4)
}

@Test func unblurredBaseFillHasReadabilityFloor() {
    let floor = AppearanceDefaults.unblurredMinimumOpacity
    #expect(floor == 0.60)
    let low = AppearanceSettings(background: .translucent, opacity: 0.3, isBlurred: false, animation: .live)
    let high = AppearanceSettings(background: .translucent, opacity: 0.9, isBlurred: false, animation: .live)
    let blurred = AppearanceSettings(background: .translucent, opacity: 0.3, isBlurred: true, animation: .live)
    let solid = AppearanceSettings(background: .solid, opacity: 0.3, isBlurred: false, animation: .live)
    #expect(low.hasReadabilityFloor)
    #expect(low.effectiveBaseFillOpacity == floor)
    // The chosen value is kept: the floor only applies to what is drawn.
    #expect(low.opacity == 0.3)
    #expect(high.effectiveBaseFillOpacity == 0.9)
    #expect(!blurred.hasReadabilityFloor)
    #expect(blurred.effectiveBaseFillOpacity == 0.3)
    #expect(!solid.hasReadabilityFloor)
    #expect(solid.effectiveBaseFillOpacity == 1)
}

@Test func blurOnlyWhenTranslucent() {
    #expect(!AppearanceSettings(background: .solid, opacity: 0.8, isBlurred: true, animation: .live).showsBlur)
    #expect(!AppearanceSettings(background: .translucent, opacity: 0.8, isBlurred: false, animation: .live).showsBlur)
    #expect(AppearanceSettings(background: .translucent, opacity: 0.8, isBlurred: true, animation: .live).showsBlur)
}

@Test func reduceTransparencyShowsSolidWithoutLosingThePreference() {
    let chosen = AppearanceSettings(background: .translucent, opacity: 0.5, isBlurred: true, animation: .still)

    let shown = chosen.adapted(reduceTransparency: true)

    #expect(shown.background == .solid)
    #expect(!shown.showsBlur)
    #expect(shown.effectiveBaseFillOpacity == AppearanceDefaults.solidOpacity)
    #expect(shown.opacity == chosen.opacity)
    #expect(shown.isBlurred == chosen.isBlurred)
    #expect(shown.animation == chosen.animation)
    #expect(chosen.adapted(reduceTransparency: false) == chosen)
}
