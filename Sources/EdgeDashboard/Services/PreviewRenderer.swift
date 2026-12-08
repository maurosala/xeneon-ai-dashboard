import AppKit
import SwiftUI
import DashboardCore

/// `EdgeDashboard --render-preview <dir>`: writes PNG snapshots of the dashboard and exits.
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
    }

    private static func render(_ state: DashboardState, size: CGSize, to url: URL) throws {
        // No clock: the still frame (phase 0), so the snapshots are reproducible.
        let view = DashboardView(
            state: state, now: PreviewData.referenceDate, anthropicUpdatedAt: PreviewData.anthropicUpdatedAt
        )
            .environment(\.hudPhase, .still)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = PreviewSettings.displayScale
        guard let image = renderer.cgImage else { throw RenderError.renderFailed(url.lastPathComponent) }
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw RenderError.encodingFailed(url.lastPathComponent)
        }
        try png.write(to: url)
        print(url.path)
    }

    private static func fileName(_ size: CGSize, suffix: String = "") -> String {
        "\(PreviewSettings.filePrefix)\(Int(size.width))x\(Int(size.height))\(suffix).\(PreviewSettings.fileExtension)"
    }
}
