import AppKit
import SwiftUI
import DashboardCore

/// `XeneonAIDashboard --render-preview <dir>`: writes JPEG snapshots of the dashboard and exits.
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
        FontRegistry.registerBundledFonts()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for variant in PreviewSettings.variants {
            try render(variant, to: directory.appending(path: fileName(variant.size, suffix: variant.suffix)))
        }
    }

    /// Animations paused on a fixed phase (`HUDMotion.restingPhase`), so the snapshots are reproducible.
    private static func render(_ variant: PreviewVariant, to url: URL) throws {
        let preferences = ConsolePreferences(supervisionEnabled: variant.supervisionEnabled)
        let state = VisibleProjection.project(variant.state, visible: preferences.visibleProviders)
        let detail = DetailSelection.resolve(
            mode: variant.detailMode, state: state, visible: preferences.visibleProviders, shown: nil,
            now: PreviewData.referenceDate, supervisionEnabled: preferences.supervisionEnabled
        )
        let view = DashboardView(
            state: state, preferences: preferences, now: PreviewData.referenceDate, macName: PreviewData.macName,
            actions: PreviewData.actions, detail: detail.content, detailMode: detail.mode, attention: variant.attention,
            presentsDetail: variant.presentsDetail,
            presentsFilter: variant.presentsFilter, room: .constant(variant.suffix == "-room")
        )
            .environment(\.hudMotion, HUDMotion(restingPhase: variant.phase))
            .environment(\.stopsMotion, variant.stopsMotion)
            .environment(\.increaseContrast, variant.increaseContrast)
            .environment(\.isSnapshot, true)
            .environment(\.systemLoadMonitor, SystemLoadMonitor(fixed: PreviewData.systemLoad))
            .defaultAppStorage(appStorage(variant))
            .frame(width: variant.size.width, height: variant.size.height)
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

    /// Registered values only (the volatile registration domain): nothing is written to any defaults domain.
    private static func appStorage(_ variant: PreviewVariant) -> UserDefaults {
        let store = UserDefaults(suiteName: PreviewSettings.appStorageSuite) ?? .standard
        store.register(defaults: [
            ConsolePreferencesKeys.inactiveGroupExpanded: variant.expandsInactiveGroup,
            ConsolePreferencesKeys.technicalExpanded: variant.expandsTechnical,
        ])
        return store
    }

    private static func fileName(_ size: CGSize, suffix: String = "") -> String {
        "\(PreviewSettings.filePrefix)\(Int(size.width))x\(Int(size.height))\(suffix).\(PreviewSettings.fileExtension)"
    }
}
