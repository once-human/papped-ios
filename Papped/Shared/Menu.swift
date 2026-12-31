import SwiftUI

/// Opens the menu at the bottom again as soon as you scroll back up. iOS only closes it.
private struct OpensMenu: ViewModifier {
    @Environment(Router.self) private var router
    /// The furthest it's gone since it last turned round.
    @State private var turn: CGFloat = 0
    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { g in
            // Bouncing at either end isn't scrolling.
            let y = g.contentOffset.y + g.contentInsets.top;
            return max(0, min(y, g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height))
        } action: { _, y in
            if router.menu {
                turn = min(turn, y); if y > turn + 14 { router.menu = false; turn = y }
            } else {
                turn = max(turn, y); if y < turn - 14 || y < 1 && turn > 1 { withAnimation(.settle) { router.menu = true }; turn = y }
            }
        }
    }
}
extension View { func opensMenu() -> some View { modifier(OpensMenu()) } }
