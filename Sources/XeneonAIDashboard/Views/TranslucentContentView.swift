import AppKit

/// Content view of the dashboard window: the SwiftUI dashboard, with a blur of the desktop behind it when asked.
/// The hosting view is never re-parented, so switching the blur keeps the SwiftUI state.
@MainActor
final class TranslucentContentView: NSView {
    private let content: NSView
    private lazy var blurView: NSVisualEffectView = {
        let view = NSVisualEffectView(frame: bounds)
        view.material = ShellSettings.blurMaterial
        view.blendingMode = ShellSettings.blurBlending
        view.state = ShellSettings.blurState
        view.appearance = NSAppearance(named: ShellSettings.blurAppearance)
        view.autoresizingMask = [.width, .height]
        return view
    }()

    init(content: NSView) {
        self.content = content
        super.init(frame: content.frame)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Puts the blur under the dashboard, or takes it away.
    func setBlur(_ isOn: Bool) {
        let isShown = blurView.superview === self
        guard isOn != isShown else { return }
        if isOn {
            blurView.frame = bounds
            addSubview(blurView, positioned: .below, relativeTo: content)
        } else {
            blurView.removeFromSuperview()
        }
    }
}
