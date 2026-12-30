import SwiftUI

// Shared by the app and its Home Screen widget.

extension Color {
    static let paper = Color(red: 0.953, green: 0.937, blue: 0.902)
    static let card = Color(red: 0.984, green: 0.976, blue: 0.953)
    static let ink = Color(red: 0.098, green: 0.09, blue: 0.086)
    static let soft = Color(red: 0.384, green: 0.357, blue: 0.329)
    static let film = Color(red: 0.078, green: 0.063, blue: 0.055)
    static let flashRed = Color(red: 0.851, green: 0.169, blue: 0.11)
    static let pencil = Color(red: 0.725, green: 0.133, blue: 0.078)
    static let envelope = Color(red: 0.949, green: 0.714, blue: 0.196)
}
extension Font {
    static func fig(_ s: CGFloat, _ w: Font.Weight = .medium) -> Font { .custom("Figtree", size: s).weight(w) }
    static func pen(_ s: CGFloat) -> Font { .custom("ReenieBeanie", size: s) }
}
