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
    /// The same, as a file to send.
    @MainActor static func file<V: View>(_ v: V, _ name: String, store: Store, screen: Screen) -> URL? {
        let r = ImageRenderer(
            content: v.environment(store).environment(\.screen, screen).environment(\.still, true).environment(\.colorScheme, .light))
        r.scale = 3; r.isOpaque = true; guard let d = r.uiImage?.jpegData(compressionQuality: 0.92) else { return nil }
        let u = FileManager.default.temporaryDirectory.appending(
            path: "\(name.filter { $0.isLetter || $0.isNumber || $0 == " " }.prefix(40)).jpg")
        return (try? d.write(to: u, options: .atomic)) != nil ? u : nil
    }
}
