import Testing
@testable import DashboardCore

/// One copy of the README sample ticker line ("…" + separator) is about 1,301 pt at layout scale 1.
private let sampleCopy = 1_301.0

@Test func edgeAtOneXNeedsAFewCopiesAtFullScale() {
    let viewport = 2_480.0 // 2560 minus the paddings
    #expect(StripTiling.copyCount(viewportWidth: viewport, copyWidth: sampleCopy) == 3)
    #expect(StripTiling.renderScale(width: sampleCopy, height: 20, displayScale: 1) == 1)
}

@Test func retinaAtLargestLayoutScaleStaysWithinTheTextureLimit() {
    let layoutScale = 1.6, copy = sampleCopy * layoutScale, viewport = 2_480.0 * layoutScale
    #expect(StripTiling.copyCount(viewportWidth: viewport, copyWidth: copy) == 3)
    let scale = StripTiling.renderScale(width: copy, height: 20 * layoutScale, displayScale: 2)
    #expect(scale == 2)
    #expect(copy * scale <= AppConstants.maxLayerTexturePixels)
}

@Test func veryLongTextIsRenderedSofterInsteadOfBlank() {
    let copy = 10_408.0 * 1.6 // the old eight-copy strip as one copy, at layout scale 1.6
    let scale = StripTiling.renderScale(width: copy, height: 32, displayScale: 2)
    #expect(scale < 1)
    #expect((copy * scale).rounded(.up) <= AppConstants.maxLayerTexturePixels)
    #expect(StripTiling.copyCount(viewportWidth: 3_968, copyWidth: copy) == 2)
}

@Test func degenerateSizesStaySafe() {
    #expect(StripTiling.copyCount(viewportWidth: 500, copyWidth: 0) == 1)
    #expect(StripTiling.copyCount(viewportWidth: 0, copyWidth: 100) == 1)
    #expect(StripTiling.copyCount(viewportWidth: 100, copyWidth: 100) == 2)
    #expect(StripTiling.renderScale(width: 0, height: 0, displayScale: 2) == 2)
}
