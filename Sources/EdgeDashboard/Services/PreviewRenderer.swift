import AppKit
import SwiftUI
import DashboardCore

/// `EdgeDashboard --render-preview <dir>`: writes JPEG snapshots of the dashboard and exits.
@MainActor
enum PreviewRenderer {
    enum RenderError: Error {
        case missingDirectory
        case renderFailed(String)
        case encodingFailed(String)
    }

    static func runIfRequested(arguments: [String] = CommandLine.arguments) {
        guard let flag = arguments.firstIndex(of: PreviewSettings.argument) else { return }
        do {
            guard arguments.indices.contains(flag + 1) else { throw RenderError.missingDirectory }
            try renderAll(to: URL(fileURLWithPath: arguments[flag + 1], isDirectory: true))
            exit(EXIT_SUCCESS)
        } catch {
            FileHandle.standardError.write(Data("\(PreviewSettings.argument): \(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func renderAll(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for size in PreviewSettings.sizes {
            try render(.sample, size: size, to: directory.appending(path: fileName(size)))
        }
        let degraded = PreviewSettings.unavailableSize
        try render(.sampleDegraded, size: degraded, to: directory.appending(path: fileName(degraded, suffix: PreviewSettings.unavailableSuffix)))
        let pulse = PreviewSettings.pulseSize
        try render(
            .sample, size: pulse, phase: PreviewSettings.pulsePhase,
            to: directory.appending(path: fileName(pulse, suffix: PreviewSettings.pulseSuffix))
        )
    }

    /// No clock: a fixed phase (the still frame by default), so the snapshots are reproducible.
    private static func render(_ state: DashboardState, size: CGSize, phase: HUDPhase = .still, to url: URL) throws {
        let preferences = ConsolePreferences()
        let view = DashboardView(
            state: VisibleProjection.project(state, visible: preferences.visibleProviders), preferences: preferences,
            now: PreviewData.referenceDate, macName: PreviewData.macName, actions: PreviewData.actions,
            anthropicUpdatedAt: PreviewData.anthropicUpdatedAt
        )
            .environment(\.hudPhase, phase)
            .environment(\.isSnapshot, true)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = PreviewSettings.displayScale
        guard let image = renderer.cgImage else { throw RenderError.renderFailed(url.lastPathComponent) }
        let properties: [NSBitmapImageRep.PropertyKey: Any] = [.compressionFactor: PreviewSettings.jpegQuality]
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: PreviewSettings.fileType, properties: properties) else {
            throw RenderError.encodingFailed(url.lastPathComponent)
        }
        try data.write(to: url)
        print(url.path)
    }

    private static func fileName(_ size: CGSize, suffix: String = "") -> String {
        "\(PreviewSettings.filePrefix)\(Int(size.width))x\(Int(size.height))\(suffix).\(PreviewSettings.fileExtension)"
    }
}
