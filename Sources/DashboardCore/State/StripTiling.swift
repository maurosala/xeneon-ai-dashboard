import Foundation

/// How a moving layer image is drawn without exceeding the GPU: the ticker renders one copy of its text and repeats
/// it, and every image is rendered at a pixel scale that keeps it within `AppConstants.maxLayerTexturePixels`.
public enum StripTiling {
    /// Copies of a strip that keep a viewport covered while the strip moves left by up to one copy: enough to span the
    /// viewport, plus the one that slides in. At least one; with an empty copy, one.
    public static func copyCount(viewportWidth: Double, copyWidth: Double) -> Int {
        guard copyWidth > 0 else { return 1 }
        return Int((max(viewportWidth, 0) / copyWidth).rounded(.up)) + 1
    }

    /// Pixels per point to render an image of `width` × `height` points: the display's, lowered when the longer side
    /// would exceed the texture limit (the image is then a little soft, never blank).
    public static func renderScale(width: Double, height: Double, displayScale: Double) -> Double {
        let longest = max(width, height).rounded(.up)
        guard longest > 0 else { return displayScale }
        return min(displayScale, AppConstants.maxLayerTexturePixels / longest)
    }
}
