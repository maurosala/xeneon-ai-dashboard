import SystemConfiguration

/// The Mac's name for the top bar: the computer name of Sharing settings, the one `Host.localizedName` gives, read
/// from SystemConfiguration so that no host-name lookup can touch the network or block the main thread.
enum MacName {
    static let current: String = SCDynamicStoreCopyComputerName(nil, nil) as String? ?? Copy.unknownMac
}
