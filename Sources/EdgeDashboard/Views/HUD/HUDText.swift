import SwiftUI

extension View {
    /// SF Mono at a base size and layout scale, tracked by `em` of that size (HUD labels, tags, metadata, times).
    func hudMono(_ size: CGFloat, tracking em: CGFloat, scale: CGFloat, weight: Font.Weight = .regular) -> some View {
        font(.hudMono(size: size, scale: scale, weight: weight))
            .tracking(Theme.tracking(em, size: size, scale: scale))
    }

    /// DIN Alternate Bold at a base size and layout scale, tracked by `em` of that size (names, large numbers).
    func hudDisplay(_ size: CGFloat, tracking em: CGFloat, scale: CGFloat) -> some View {
        font(.hudDisplay(size: size, scale: scale))
            .tracking(Theme.tracking(em, size: size, scale: scale))
    }
}
