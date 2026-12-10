// Generates the XeneonAIDashboard app icon: silky flowing waves (pearl, coral,
// violet, blue) inside a macOS rounded-square. Usage:
//   swift scripts/generate-icon.swift <output-1024.png>   (usato da scripts/make-icon.sh)
import AppKit
import CoreImage

let canvas: CGFloat = 1024
let boxInset: CGFloat = 100
let boxSize: CGFloat = 824
let cornerRadius: CGFloat = 185
let box = CGRect(x: boxInset, y: boxInset, width: boxSize, height: boxSize)
let fullRect = CGRect(x: 0, y: 0, width: canvas, height: canvas)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let ciContext = CIContext()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Unit coordinates inside the icon box, y measured from the top.
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: box.minX + x * boxSize, y: box.minY + (1 - y) * boxSize)
}

func makeContext() -> CGContext {
    CGContext(
        data: nil, width: Int(canvas), height: Int(canvas), bitsPerComponent: 8,
        bytesPerRow: 0, space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

func layer(blur radius: CGFloat = 0, _ draw: (CGContext) -> Void) -> CGImage {
    let context = makeContext()
    draw(context)
    let image = context.makeImage()!
    guard radius > 0 else { return image }
    let blurred = CIImage(cgImage: image)
        .clampedToExtent()
        .applyingGaussianBlur(sigma: Double(radius))
        .cropped(to: fullRect)
    return ciContext.createCGImage(blurred, from: fullRect)!
}

struct Wave {
    let start: (CGFloat, CGFloat)
    let control1: (CGFloat, CGFloat)
    let control2: (CGFloat, CGFloat)
    let end: (CGFloat, CGFloat)

    func shifted(_ dy: CGFloat, bend: CGFloat = 0) -> Wave {
        Wave(
            start: (start.0, start.1 + dy),
            control1: (control1.0, control1.1 + dy + bend),
            control2: (control2.0, control2.1 + dy - bend),
            end: (end.0, end.1 + dy)
        )
    }

    func path() -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: point(start.0, start.1))
        path.addCurve(to: point(end.0, end.1),
                      control1: point(control1.0, control1.1),
                      control2: point(control2.0, control2.1))
        return path
    }

    /// Closed band between this curve and `lower`.
    func band(to lower: Wave) -> CGMutablePath {
        let path = self.path()
        path.addLine(to: point(lower.end.0, lower.end.1))
        path.addCurve(to: point(lower.start.0, lower.start.1),
                      control1: point(lower.control2.0, lower.control2.1),
                      control2: point(lower.control1.0, lower.control1.1))
        path.closeSubpath()
        return path
    }
}

struct Blob {
    let x: CGFloat, y: CGFloat, radius: CGFloat, hex: UInt32, alpha: CGFloat
}

// Colour fields: peach/coral top-left, deep violet-blue bottom-left,
// blue on the right, pearl highlights top-right and bottom-right.
let blobs: [Blob] = [
    Blob(x: 0.08, y: 0.15, radius: 0.55, hex: 0xF79A7E, alpha: 1.00),
    Blob(x: 0.32, y: 0.42, radius: 0.42, hex: 0xEC5A72, alpha: 0.95),
    Blob(x: 0.60, y: 0.25, radius: 0.32, hex: 0xF2A9BD, alpha: 0.75),
    Blob(x: 0.06, y: 0.90, radius: 0.55, hex: 0x2F38C8, alpha: 1.00),
    Blob(x: 0.42, y: 0.80, radius: 0.40, hex: 0x7B45D0, alpha: 0.95),
    Blob(x: 0.95, y: 0.58, radius: 0.45, hex: 0x4D6EF0, alpha: 0.95),
    Blob(x: 0.88, y: 0.12, radius: 0.40, hex: 0xEDE6F6, alpha: 0.90),
    Blob(x: 0.82, y: 0.95, radius: 0.35, hex: 0xF4F0FA, alpha: 0.85),
]

let mainWave = Wave(start: (-0.15, 0.80), control1: (0.28, 0.12), control2: (0.52, 0.98), end: (1.15, 0.18))
let lowerWave = Wave(start: (-0.15, 1.05), control1: (0.32, 0.55), control2: (0.60, 1.15), end: (1.15, 0.55))
let upperWave = Wave(start: (-0.15, 0.40), control1: (0.25, -0.10), control2: (0.55, 0.55), end: (1.15, -0.02))

let iconShape = CGPath(roundedRect: box, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

let colourField = layer(blur: 32) { context in
    context.setFillColor(color(0xEFEAF4))
    context.fill(fullRect)
    for blob in blobs {
        let center = point(blob.x, blob.y)
        let gradient = CGGradient(colorsSpace: colorSpace,
                                  colors: [color(blob.hex, blob.alpha), color(blob.hex, 0)] as CFArray,
                                  locations: [0, 1])!
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: blob.radius * boxSize,
                                   options: [])
    }
}

func shadow(under wave: Wave, hex: UInt32, alpha: CGFloat, width: CGFloat, blur: CGFloat) -> CGImage {
    layer(blur: blur) { context in
        context.addPath(wave.path())
        context.setStrokeColor(color(hex, alpha))
        context.setLineWidth(width)
        context.strokePath()
    }
}

func ribbon(top: Wave, bottom: Wave, alpha: CGFloat, blur: CGFloat) -> CGImage {
    layer(blur: blur) { context in
        context.addPath(top.band(to: bottom))
        context.clip()
        let gradient = CGGradient(colorsSpace: colorSpace,
                                  colors: [color(0xFFFFFF, alpha), color(0xFFFFFF, alpha * 0.15)] as CFArray,
                                  locations: [0, 1])!
        context.drawLinearGradient(gradient, start: point(0.5, 0.2), end: point(0.5, 0.95), options: [])
    }
}

func highlight(_ wave: Wave, alpha: CGFloat, width: CGFloat, blur: CGFloat) -> CGImage {
    layer(blur: blur) { context in
        context.addPath(wave.path())
        context.setStrokeColor(color(0xFFFFFF, alpha))
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.strokePath()
    }
}

let artLayers: [CGImage] = [
    colourField,
    shadow(under: mainWave.shifted(0.19), hex: 0x3A2AA8, alpha: 0.55, width: 90, blur: 38),
    ribbon(top: mainWave, bottom: mainWave.shifted(0.15, bend: 0.05), alpha: 0.85, blur: 10),
    highlight(mainWave, alpha: 0.55, width: 26, blur: 14),
    highlight(mainWave, alpha: 0.95, width: 4, blur: 1.5),
    shadow(under: lowerWave.shifted(0.08), hex: 0x1E2490, alpha: 0.45, width: 60, blur: 28),
    ribbon(top: lowerWave, bottom: lowerWave.shifted(0.09, bend: 0.03), alpha: 0.55, blur: 9),
    highlight(lowerWave, alpha: 0.75, width: 3, blur: 1.5),
    ribbon(top: upperWave, bottom: upperWave.shifted(0.07, bend: 0.02), alpha: 0.35, blur: 12),
    highlight(upperWave, alpha: 0.6, width: 3, blur: 2),
]

let output = makeContext()

// Soft drop shadow beneath the rounded square.
output.saveGState()
output.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.30))
output.addPath(iconShape)
output.setFillColor(color(0xEFEAF4))
output.fillPath()
output.restoreGState()

output.saveGState()
output.addPath(iconShape)
output.clip()
for image in artLayers {
    output.draw(image, in: fullRect)
}
// Glass sheen on the top half.
let sheen = CGGradient(colorsSpace: colorSpace,
                       colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)] as CFArray,
                       locations: [0, 1])!
output.drawLinearGradient(sheen, start: point(0.5, 0), end: point(0.5, 0.5), options: [])
output.restoreGState()

// Thin inner rim.
output.addPath(iconShape)
output.setStrokeColor(color(0xFFFFFF, 0.30))
output.setLineWidth(2)
output.strokePath()

let outputPath = CommandLine.arguments.dropFirst().first ?? "AppIcon-1024.png"
let rep = NSBitmapImageRep(cgImage: output.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath)")
