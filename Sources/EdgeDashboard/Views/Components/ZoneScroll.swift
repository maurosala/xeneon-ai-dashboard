import SwiftUI

/// A zone's own vertical scrolling (nothing scrolls sideways). `ImageRenderer` draws a `ScrollView` blank, so the
/// `--render-preview` snapshots (`\.isSnapshot`) show the top of the content, clipped like the scroll viewport.
struct ZoneScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.isSnapshot) private var isSnapshot

    var body: some View {
        if isSnapshot {
            // `minHeight: 0` makes the frame the zone's height even when the content is taller, so it clips there.
            content
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: false) { content }
        }
    }
}

extension EnvironmentValues {
    /// Set by `PreviewRenderer`: the view is drawn once into an image, not shown in a window.
    @Entry var isSnapshot = false
}
