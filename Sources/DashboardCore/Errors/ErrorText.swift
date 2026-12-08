import Foundation

/// One-line description of an error for the dashboard corner note.
public enum ErrorText {
    /// System (Cocoa/POSIX) errors use their readable `localizedDescription` instead of the full
    /// "Error Domain=… UserInfo={…}" dump; the app's own errors keep their `description`.
    public static func short(_ error: Error) -> String {
        let bridged = error as NSError
        let systemDomains: Set<String> = [NSCocoaErrorDomain, NSPOSIXErrorDomain]
        return systemDomains.contains(bridged.domain) ? bridged.localizedDescription : String(describing: error)
    }
}
