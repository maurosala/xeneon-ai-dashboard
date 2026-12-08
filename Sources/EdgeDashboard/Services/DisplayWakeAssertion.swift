import Foundation
import IOKit.pwr_mgt

/// Keeps every display from sleeping for inactivity while enabled (`kIOPMAssertPreventUserIdleDisplaySleep`).
/// macOS cannot limit it to one screen. Released when disabled, on deinit and at app termination.
final class DisplayWakeAssertion {
    private let reason: String
    private var assertionID: IOPMAssertionID?

    init(reason: String) {
        self.reason = reason
    }

    deinit {
        release()
    }

    var isEnabled: Bool {
        get { assertionID != nil }
        set { newValue ? acquire() : release() }
    }

    func release() {
        guard let assertionID else { return }
        IOPMAssertionRelease(assertionID)
        self.assertionID = nil
    }

    private func acquire() {
        guard assertionID == nil else { return }
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &id
        )
        guard result == kIOReturnSuccess else {
            FileHandle.standardError.write(Data("IOPMAssertionCreateWithName failed: \(result)\n".utf8))
            return
        }
        assertionID = id
    }
}
