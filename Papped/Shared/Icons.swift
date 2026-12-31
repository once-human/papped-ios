import SwiftUI

/// The menu's icons come from the world of being papped: the front page you end up on, the shades you hide behind, the flash that gets you,
/// and the drink you had in your hand. Thin lines, one weight. The flash is always red, and the only picture is your own face.
@MainActor enum MenuIcon {
    static let home = "tab-home", friends = "tab-friends", post = "tab-post", nights = "tab-nights"
    private static var made: [String: UIImage] = [:]
    /// You, in a plain circle. Your letter if you haven't got a picture.
    static func you(_ s: Store, _ on: Bool) -> UIImage {
        let f = s.data.flip, key = "\(f?.file?.uuidString ?? s.data.name)\(f.map { "\($0.back)" } ?? "")\(on)"
        if let i = made[key] { return i }
        let size = CGSize(width: 30, height: 30), o = UIGraphicsImageRendererFormat(); o.scale = 3; o.opaque = false
        var whole = f == nil
        let i = UIGraphicsImageRenderer(size: size, format: o).image { _ in
            let all = CGRect(origin: .zero, size: size), r = all.insetBy(dx: on ? 3 : 1.5, dy: on ? 3 : 1.5)
            if on {
                UIColor(Color.flashRed).setStroke(); let p = UIBezierPath(ovalIn: all.insetBy(dx: 1, dy: 1)); p.lineWidth = 2; p.stroke()
            }
            UIBezierPath(ovalIn: r).addClip(); let own = Flip.Back.of(s.data.name)
            UIColor(f.flatMap { [.none, .room].contains($0.back) ? nil : $0.back.color } ?? own.color ?? .envelope).setFill(); UIRectFill(r)
            if let f, let g = Reels.now(f, 0.6, s)?.first {
                let w = r.width * 1.25;
                UIImage(cgImage: g).draw(in: CGRect(x: r.midX - w / 2, y: r.minY + 0.5, width: w, height: w * 1.25)); whole = true
            } else if let font = UIFont(name: "Figtree-Regular", size: 16) ?? UIFont(name: "Figtree", size: 16) {
                let
                    t = NSAttributedString(
                        string: String(s.data.name.prefix(1)),
                        attributes: [.font: font, .foregroundColor: UIColor([.red, .blue].contains(own) ? Color.card : .ink)]), b = t.size()
                t.draw(at: CGPoint(x: r.midX - b.width / 2, y: r.midY - b.height / 2))
            }
        }.withRenderingMode(.alwaysOriginal)
        if whole { if made.count > 12 { made = [:] }; made[key] = i }; return i
    }
}

#if DEBUG
    /// Things that normally come up from the bottom, laid flat.
    struct SheetSheet: View {
        @Environment(Store.self) private var store
        let which: String
        var body: some View {
            Group {
                switch which {
                case "flat-write": NowWriter()
                case "flat-read": if let n = store.nows.first(where: { $0.now.file != nil }) { NowReader(friend: n.friend, now: n.now) }
                case "flat-react": Reactor { _ in }
                case "flat-send": SendSheet { _ in }
                default: if let p = store.feed.first(where: { store.isMine($0) }) ?? store.feed.first { TagSheet(pap: p) }
                }
            }.padding(.top, 40).frame(maxWidth: .infinity, maxHeight: .infinity).background { Stock(.paper).ignoresSafeArea() }
        }
    }
    /// The menu's icons at the size they really are, and larger.
    struct IconSheet: View {
        @Environment(Store.self) private var store
        var body: some View {
            VStack(spacing: 50) {
                ForEach([24.0, 48], id: \.self) { z in
                    HStack(spacing: z * 0.8) {
                        ForEach([MenuIcon.home, MenuIcon.friends, MenuIcon.post, MenuIcon.nights], id: \.self) {
                            Image($0).resizable().frame(width: z * 1.2, height: z * 1.2)
                        }
                    }
                }
                Image(uiImage: MenuIcon.you(store, false))
            }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).background { Stock(.paper).ignoresSafeArea() }
        }
    }
#endif
