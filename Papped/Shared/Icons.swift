import SwiftUI

/// The menu is set in type, like the contents line of a magazine. Where you are gets circled in grease pencil, the way a photo does.
/// The one thing that isn't a word on its own is Post, which is the red button.
@MainActor enum MenuIcon {
    private static var made: [String: UIImage] = [:]
    /// One colour, so the bar can turn it white over a dark photo.
    /// How many things are waiting goes after it, small and raised, like a footnote.
    static func word(_ t: String, _ on: Bool, _ n: Int = 0) -> UIImage {
        draw("\(t)\(on)\(min(n, 10))", .alwaysTemplate) {
            HStack(alignment: .top, spacing: 1.5) {
                Text(t).font(.fig(17, .semibold)).tracking(-0.6)
                if n > 0 { Text(n > 9 ? "9+" : "\(n)").font(.fig(11, .bold)).offset(y: -1) }
            }.fixedSize().padding(.horizontal, 7).frame(height: 38).background {
                if on {
                    Ring().stroke(style: .init(lineWidth: 2.4, lineCap: .round)).padding(.vertical, 2).padding(.horizontal, -3)
                        .rotationEffect(.degrees(-2))
                }
            }.padding(.horizontal, 5)
        }
    }
    static var post: UIImage {
        draw("post", .alwaysOriginal) {
            Text("Post").font(.fig(17, .semibold)).tracking(-0.6).foregroundStyle(Color.card).fixedSize().padding(.horizontal, 15).frame(
                height: 38
            ).background(
                Color.flashRed, in: Capsule())
        }
    }
    private static func draw<V: View>(_ k: String, _ m: UIImage.RenderingMode, @ViewBuilder _ v: () -> V) -> UIImage {
        if let i = made[k] { return i }; let r = ImageRenderer(content: v().foregroundStyle(.black)); r.scale = 3; r.isOpaque = false
        guard let i = r.uiImage?.withRenderingMode(m) else { return UIImage() }; made[k] = i; return i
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
    /// The menu's words, large, and at the size they really are.
    struct IconSheet: View {
        var body: some View {
            let w = ["Home", "Friends", "Nights", "You"]
            VStack(spacing: 24) {
                ForEach(w, id: \.self) { t in
                    HStack(spacing: 40) {
                        Image(uiImage: MenuIcon.word(t, false, t == "Friends" ? 3 : 0)).resizable().scaledToFit().frame(height: 76)
                        Image(uiImage: MenuIcon.word(t, true, t == "Friends" ? 12 : 0)).resizable().scaledToFit().frame(height: 76)
                            .foregroundStyle(Color.flashRed)
                    }
                }
                Image(uiImage: MenuIcon.post).resizable().scaledToFit().frame(height: 76)
            }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).background { Stock(.paper).ignoresSafeArea() }
        }
    }
#endif
