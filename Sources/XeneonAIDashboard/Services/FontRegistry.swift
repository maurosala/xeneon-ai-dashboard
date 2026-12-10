import CoreText
import DashboardCore
import Foundation

/// Registers the bundled `.ttf` files for this process, before anything is drawn. A face that is not registered
/// falls back to the system font in SwiftUI, so a failure here only changes the look.
@MainActor
enum FontRegistry {
    @discardableResult
    static func registerBundledFonts(log: (String) -> Void = { DashboardEngine.logToStandardError($0) }) -> Bool {
        let executable = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        let candidates = FontDirectoryLocator.candidates(bundleResources: Bundle.main.resourceURL, executable: executable)
        let files = candidates.lazy.compactMap(fontFiles(in:)).first
        guard let files, registerAll(files) else {
            log(CopyFonts.unavailable)
            return false
        }
        return true
    }

    private static func fontFiles(in directory: URL) -> [URL]? {
        let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let files = (contents ?? []).filter { $0.pathExtension == CopyFonts.fileExtension }
        return files.isEmpty ? nil : files
    }

    /// True when every file is registered (or was already, e.g. a second call).
    private static func registerAll(_ files: [URL]) -> Bool {
        files.allSatisfy { url in
            var error: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { return true }
            let code = error.map { CFErrorGetCode($0.takeRetainedValue()) }
            return code == CTFontManagerError.alreadyRegistered.rawValue
        }
    }
}
