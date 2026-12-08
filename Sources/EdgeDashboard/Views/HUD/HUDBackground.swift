import SwiftUI
import DashboardCore

/// The HUD backdrop: dark base with a radial glow from below, a drifting grid, a falling scan band and fixed
/// scanlines. The static layers are separate views so they are not redrawn when the phase moves; the moving ones
/// only change an offset. Only the base (color and glow) follows `baseFillOpacity`, for the translucent window.
///
/// The grid drifts about 0.05 pt a frame: its offset is snapped to whole device pixels, so the masked grid layer
/// changes (and is re-rendered) only when it has moved a full pixel, and its 1-pt lines never land between pixels.
struct HUDBackground: View {
    let size: CGSize
    let scale: CGFloat
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity
    @Environment(\.hudPhase) private var phase
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let cell = CGFloat(HUDTiming.gridCell) * scale
        let drift = snappedToPixels(CGFloat(phase.gridOffsetFraction) * cell - cell)
        let band = Theme.Backdrop.scanBandHeight * scale
        ZStack(alignment: .topLeading) {
            BackgroundGlow()
                .opacity(baseFillOpacity)
            GridLines(cell: cell)
                .frame(width: size.width + cell, height: size.height + cell)
                .offset(x: drift, y: drift)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .mask(GridMask())
                .opacity(Theme.Opacity.gridLayer)
            ScanBand()
                .frame(width: size.width, height: band)
                .offset(y: CGFloat(phase.scanFraction) * (size.height + band) - band)
            Scanlines()
                .opacity(Theme.Opacity.scanlines)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .allowsHitTesting(false)
    }

    private func snappedToPixels(_ points: CGFloat) -> CGFloat {
        (points * displayScale).rounded() / displayScale
    }
}

/// Background color with the glow rising from the bottom center.
private struct BackgroundGlow: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.Palette.background))
            context.fillRadialEllipse(
                center: Theme.Backdrop.glowCenter, size: size,
                gradient: Gradient(stops: [
                    .init(color: Theme.Palette.backgroundGlow, location: 0),
                    .init(color: Theme.Palette.background, location: Theme.Backdrop.glowEndStop),
                ])
            )
        }
    }
}

/// One grid line every `cell` points, both ways.
private struct GridLines: View {
    let cell: CGFloat

    var body: some View {
        Canvas { context, size in
            var path = Path()
            for x in stride(from: 0, through: size.width, by: cell) {
                path.addRect(CGRect(x: x, y: 0, width: Theme.Backdrop.gridLineWidth, height: size.height))
            }
            for y in stride(from: 0, through: size.height, by: cell) {
                path.addRect(CGRect(x: 0, y: y, width: size.width, height: Theme.Backdrop.gridLineWidth))
            }
            context.fill(path, with: .color(Theme.Palette.gridLine))
        }
    }
}

/// Fades the grid out away from the middle.
private struct GridMask: View {
    var body: some View {
        Canvas { context, size in
            context.fillRadialEllipse(
                center: Theme.Backdrop.gridMaskCenter, size: size,
                gradient: Gradient(stops: [
                    .init(color: .black, location: Theme.Backdrop.gridMaskStartStop),
                    .init(color: .clear, location: Theme.Backdrop.gridMaskEndStop),
                ])
            )
        }
    }
}

private struct ScanBand: View {
    var body: some View {
        LinearGradient(colors: [.clear, Theme.Palette.scanBand, .clear], startPoint: .top, endPoint: .bottom)
    }
}

private struct Scanlines: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let period = Theme.Backdrop.scanlinePeriod
            let thickness = Theme.Backdrop.scanlineThickness
            for y in stride(from: period - thickness, to: size.height, by: period) {
                path.addRect(CGRect(x: 0, y: y, width: size.width, height: thickness))
            }
            context.fill(path, with: .color(Theme.Palette.scanlineShade.opacity(Theme.Opacity.scanlineShade)))
        }
    }
}

private extension GraphicsContext {
    /// CSS `radial-gradient(ellipse at <center>, …)`: an ellipse through the farthest corner, with the gradient's
    /// locations as fractions of it. Drawn as a circle stretched vertically.
    func fillRadialEllipse(center unit: UnitPoint, size: CGSize, gradient: Gradient) {
        let center = CGPoint(x: unit.x * size.width, y: unit.y * size.height)
        // Farthest side on each axis, times √2 to pass through the farthest corner.
        let radiusX = max(center.x, size.width - center.x) * 2.squareRoot()
        let radiusY = max(center.y, size.height - center.y) * 2.squareRoot()
        guard radiusX > 0, radiusY > 0 else { return }
        var context = self
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: 1, y: radiusY / radiusX)
        context.fill(
            Path(ellipseIn: CGRect(x: -radiusX, y: -radiusX, width: 2 * radiusX, height: 2 * radiusX)),
            with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: radiusX)
        )
    }
}
