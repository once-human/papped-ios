import SwiftUI

/// Pictures made to leave the app. Each one is a reason for somebody else to ask what Papped is.
enum Darkcloth {
    /// Draws a view, paper and all, at three times its size.
    @MainActor static func image<V: View>(_ v: V, store: Store, screen: Screen) -> Image? {
        let r = ImageRenderer(
            content: v.environment(store).environment(\.screen, screen).environment(\.still, true).environment(
                \.colorScheme, .light))
        r.scale = 3; r.isOpaque = true
        return r.uiImage.map { Image(uiImage: $0) }
    }
}
