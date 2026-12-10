import AppKit
import SwiftUI

/// An empty view that hands the `NSWindow` it is placed in to `onWindow`, each time it joins a window.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> ReportingView {
        let view = ReportingView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: ReportingView, context: Context) {
        view.onWindow = onWindow
    }

    final class ReportingView: NSView {
        var onWindow: (@MainActor (NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }
}
