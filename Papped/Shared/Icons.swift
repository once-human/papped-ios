import SwiftUI

/// The menu's icons: one weight, one colour, no decoration. Solid where you are. The only picture is your own face.
@MainActor enum MenuIcon {
    private static var made: [String: UIImage] = [:]
    /// You, in a plain circle. Your letter if you haven't got a picture.
    static func you(_ s: Store, _ on: Bool) -> UIImage {
        let f = s.data.flip, key = "\(f?.file?.uuidString ?? s.data.name)\(f.map { "\($0.back)" } ?? "")\(on)"
        if let i = made[key] { return i }
        let size = CGSize(width: 28, height: 28), o = UIGraphicsImageRendererFormat(); o.scale = 3; o.opaque = false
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
            } else if let font = UIFont(name: "Figtree-Regular", size: 15) ?? UIFont(name: "Figtree", size: 15) {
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
            }.padding(.top, 40).frame(maxWidth: .infinity, maxHeight: .infinity).background {
                Color.paper.overlay { Paper() }.ignoresSafeArea()
            }
        }
    }
    /// The menu's icons, large, and at the size they really are.
    struct IconSheet: View {
        @Environment(Store.self) private var store
        var body: some View {
            let names = ["tab-home", "tab-friends", "tab-nights", "tab-camera", "tab-home-on", "tab-friends-on", "tab-nights-on"]
            VStack(spacing: 26) {
                LazyVGrid(columns: [GridItem(), GridItem()], spacing: 22) {
                    ForEach(names, id: \.self) { n in Image(n).resizable().scaledToFit().frame(height: 110) }
                    Image(uiImage: MenuIcon.you(store, true)).resizable().scaledToFit().frame(height: 110)
                }
                HStack(spacing: 34) { ForEach(names.prefix(4), id: \.self) { Image($0) } }
            }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
        }
    }
#endif
