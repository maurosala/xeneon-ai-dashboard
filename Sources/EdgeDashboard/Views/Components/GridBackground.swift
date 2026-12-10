import SwiftUI
import DashboardCore

/// The console backdrop: the background colour with a square grid. Static: it reads no phase, so it is drawn again
/// only when the size, the scale or `baseFillOpacity` change. Only the base colour follows `baseFillOpacity` (the
/// translucent window); the grid lines stay.
struct GridBackground: View {
    let size: CGSize
    let scale: CGFloat
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity

    var body: some View {
        Canvas { context, size in
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(Theme.Palette.background.opacity(baseFillOpacity))
            )
            let step = Theme.Component.gridStep * scale
            let width = Theme.Component.gridLineWidth * scale
            guard step > 0 else { return }
            var path = Path()
            for x in stride(from: 0, through: size.width, by: step) {
                path.addRect(CGRect(x: x, y: 0, width: width, height: size.height))
            }
            for y in stride(from: 0, through: size.height, by: step) {
                path.addRect(CGRect(x: 0, y: y, width: size.width, height: width))
            }
            context.fill(path, with: .color(Theme.Palette.gridLine))
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .allowsHitTesting(false)
    }
}
