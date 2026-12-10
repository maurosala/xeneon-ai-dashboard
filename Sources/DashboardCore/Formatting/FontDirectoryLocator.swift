import Foundation

/// Where to look for the bundled `.ttf` files, in order of preference. Pure path logic: it touches no disk.
public enum FontDirectoryLocator {
    /// 1. `bundleResources/Fonts`; 2. `<parent>/resources/fonts` for up to `maxParents` parents of `executable`,
    /// nearest first (covers `swift run` and `.build/…/XeneonAIDashboard --render-preview`). Inside an installed `.app`
    /// only the bundle's own `Fonts` is a candidate: the walk would reach `~/Applications` and beyond.
    public static func candidates(bundleResources: URL?, executable: URL) -> [URL] {
        var result: [URL] = []
        if let bundleResources {
            result.append(bundleResources.appending(path: FontLocationCopy.bundleDirectory, directoryHint: .isDirectory))
        }
        guard !isInsideAppBundle(executable) else { return result }
        var parent = executable.deletingLastPathComponent()
        for _ in 0..<FontLocationCopy.maxParents {
            result.append(parent.appending(path: FontLocationCopy.repositoryDirectory, directoryHint: .isDirectory))
            let next = parent.deletingLastPathComponent()
            if next.path == parent.path { break }
            parent = next
        }
        return result
    }

    private static func isInsideAppBundle(_ executable: URL) -> Bool {
        let macOS = executable.deletingLastPathComponent()
        let contents = macOS.deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        return macOS.lastPathComponent == FontLocationCopy.appExecutableDirectory
            && contents.lastPathComponent == FontLocationCopy.appContentsDirectory
            && app.pathExtension == FontLocationCopy.appBundleExtension
    }
}
