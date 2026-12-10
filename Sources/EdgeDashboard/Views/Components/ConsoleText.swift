import SwiftUI

extension View {
    /// SF Mono at a base size and layout scale, tracked by `em` of that size (labels, tags, metadata, times).
    func consoleMono(_ size: CGFloat, tracking em: CGFloat, scale: CGFloat, weight: Font.Weight = .regular) -> some View {
        font(.consoleMono(size: size, scale: scale, weight: weight))
            .tracking(Theme.tracking(em, size: size, scale: scale))
    }

    /// DIN Alternate Bold at a base size and layout scale, tracked by `em` of that size (names, large numbers).
    func consoleDisplay(_ size: CGFloat, tracking em: CGFloat, scale: CGFloat) -> some View {
        font(.consoleDisplay(size: size, scale: scale))
            .tracking(Theme.tracking(em, size: size, scale: scale))
    }
}
