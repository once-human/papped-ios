import PhotosUI
import SwiftUI

extension Flip {
    /// The colour behind them. Older pictures had none, or black.
    func paper(_ name: String) -> Color { (Back.papers.contains(back) ? back : .of(name)).color ?? .envelope }
}
extension Flip.Back {
    var color: Color? {
        switch self {
        case .yellow: .envelope;
        case .red: .flashRed;
        case .blue: Ink.blue.color;
        case .pink: Ink.pink.color;
        case .paper: .card;
        case .black: .film;
        case .none, .room: nil
        }
    }
    var name: String {
        switch self {
        case .none: "No background";
        case .room: "As it was filmed";
        default: rawValue.capitalized
        }
    }
}

/// Sheets of frames, ready to play. The small ones are shared by every list they appear in.
@MainActor enum Reels {
    private final class Reel { let f: [CGImage]; init(_ f: [CGImage]) { self.f = f } }
    private static let cache: NSCache<NSString, Reel> = {
        let c = NSCache<NSString, Reel>(); c.totalCostLimit = 90_000_000; return c
    }()
    static func ready(_ f: Flip, small: Bool) -> [CGImage]? {
        f.file.flatMap { cache.object(forKey: "\($0)\(small)" as NSString)?.f }
    }
    static func load(_ f: Flip, small: Bool, _ store: Store) -> [CGImage] {
        if let r = ready(f, small: small) { return r }
        guard let id = f.file, let d = store.raw(id), let r = Flip.frames(d, count: f.count, small: small) else { return [] }
        cache.setObject(
            Reel(r), forKey: "\(id)\(small)" as NSString, cost: r.count * (r.first.map { $0.width * $0.height * 4 } ?? 0));
        return r
    }
}

/// Plays a moving picture. In a list it moves for a moment, then rests.
struct FlipView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.still) private var still
    let flip: Flip
    var lively = false
    var small = true
    @State private var frames: [CGImage] = []
    var body: some View {
        let f =
            frames.isEmpty
            ? (still ? Reels.load(flip, small: small, store) : Reels.ready(flip, small: small) ?? []) : frames
        // Everyone starts at a different moment, or a list would blink in time.
        let late = Double(flip.file?.uuid.0 ?? 0) / 30
        TimelineView(.animation(minimumInterval: Flip.each(f.count), paused: (f.count < 2 && !lively) || calm || still)) { t in
            let i = calm || still ? 0 : Flip.frame(t.date.timeIntervalSinceReferenceDate + late, of: f.count, resting: !lively)
            if f.indices.contains(i) {
                Image(decorative: f[i], scale: 1).resizable().interpolation(.high)
                    .rotationEffect(
                        .degrees(f.count == 1 && lively && !calm && !still ? Flip.rock(t.date.timeIntervalSinceReferenceDate + late) : 0),
                        anchor: .bottom)
            } else {
                Color.clear
            }
        }
        .task(id: flip.file) { frames = Reels.load(flip, small: small, store) }
    }
}

/// Somebody's picture, wherever their name is: them, leaning out of the top of a small Polaroid. Without a picture, their first letter.
/// Stickers are the only thing without a frame.
struct FaceStamp: View {
    enum Who: Hashable { case me, friend(Friend), name(String), letter(String), flip(Flip) }
    @Environment(Store.self) private var store
    let who: Who
    var size: CGFloat = 54
    var lively = false
    init(friend: Friend, size: CGFloat = 54, lively: Bool = false) { who = .friend(friend); self.size = size; self.lively = lively }
    init(_ who: Who, size: CGFloat = 54, lively: Bool = false) { self.who = who; self.size = size; self.lively = lively }
    /// Whoever posted it.
    init(_ p: Pap, _ store: Store, size: CGFloat) {
        self.init(store.isMine(p) ? .me : store.friends.first { $0.id == p.owner }.map(Who.friend) ?? .name(p.who), size: size)
    }
    /// Whoever said it.
    init(_ r: Remark, _ store: Store, size: CGFloat) {
        self.init(
            r.byID == store.identity.id ? .me : store.friends.first { $0.id == r.byID }.map(Who.friend) ?? .name(r.by), size: size)
    }
    private var seen: (flip: Flip?, name: String) {
        switch who {
        case .me: (store.data.flip, store.data.name)
        case .friend(let f): (f.flip, f.name)
        case .flip(let f): (f, store.data.name)
        case .letter(let n): (nil, n)
        case .name(let n): n == store.data.name ? (store.data.flip, n) : (store.friend(named: n)?.flip, n)
        }
    }
    var body: some View {
        let s = seen, edge = max(1.5, size * 0.05), h = size * 1.2
        Group {
            if let f = s.flip, f.sticker == true {
                FlipView(flip: f, lively: lively, small: size <= 80).aspectRatio(0.8, contentMode: .fit)
            } else if let f = s.flip, f.file != nil {
                let w = size - edge * 2, rim = size * 0.085, inside = h - edge - rim
                let v = FlipView(flip: f, lively: lively, small: size <= 80)
                if f.back == .room {
                    v.aspectRatio(0.8, contentMode: .fill).frame(width: w, height: inside).clipped().padding([.horizontal, .top], edge)
                        .padding(
                            .bottom, rim
                        ).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 2, y: 1)
                } else {
                    ZStack(alignment: .bottom) {
                        Color.card.frame(height: h).shadow(color: .ink.opacity(0.25), radius: 2, y: 1)
                        f.paper(s.name).overlay(
                            LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                        ).frame(
                            width: w, height: inside
                        ).padding(.bottom, rim)
                        // Wider than the frame, so the face is big. The sides stay inside it, and the head comes out over the top.
                        v.frame(width: w * Self.close, height: w * Self.close * 1.25).shadow(
                            color: .black.opacity(0.22), radius: size * 0.025, y: size * 0.012
                        )
                        .frame(width: w, height: w * Self.close * 1.25 - size * 0.03, alignment: .bottom).clipped().padding(.bottom, rim)
                        // The front of the frame is in front of them.
                        Color.card.frame(height: rim)
                    }.frame(width: size, height: h, alignment: .bottom)
                }
            } else {
                let c = Flip.Back.of(s.name)
                ZStack {
                    c.color
                    Text(s.name.prefix(1)).font(.pen(size * 0.8)).foregroundStyle([.red, .blue].contains(c) ? Color.card : Color.ink)
                }.frame(width: size - edge * 2, height: h - edge * 2).clipped().padding(edge).background(Color.card).shadow(
                    color: .ink.opacity(0.25), radius: 2, y: 1)
            }
        }.frame(width: size, height: h, alignment: .bottom).accessibilityHidden(true)
    }
    static let close: CGFloat = 1.12
}

/// Your picture: what's behind you, and ways to get a new one.
struct PictureEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    var film: () -> Void
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var trouble: String?
    var body: some View {
        VStack(spacing: 0) {
            FaceStamp(.me, size: min(230, screen.size.height * 0.27), lively: true).rotationEffect(.degrees(-1.5)).overlay {
                if busy { ProgressView().controlSize(.large) }
            }
            .animation(.settle, value: store.data.flip)
            shelf(store.data.flips ?? [])
            if store.data.flip != nil {
                HStack(spacing: 10) { ForEach(Flip.Back.papers + [.room], id: \.self, content: swatch) }.padding(.top, 24)
            }
            HStack(spacing: 10) {
                Button {
                    film()
                } label: {
                    choice("Film a new one", "video")
                }
                PhotosPicker(selection: $picked, matching: .images) { choice("Use a photo", "photo") }
            }.buttonStyle(.plain).padding(.top, 22).disabled(busy)
            if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil).multilineTextAlignment(.center).padding(.top, 14) }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).frame(maxWidth: .infinity)
            .sensoryFeedback(.selection, trigger: store.data.flip?.back)
            .onChange(of: picked) { _, p in if let p { use(p) } }
    }
    /// Your letter, and the pictures you kept. Tap to wear one, hold to delete it.
    private func shelf(_ all: [Flip]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                if store.data.flip != nil {
                    Button {
                        withAnimation(.settle) { store.bare() }
                    } label: {
                        FaceStamp(.letter(store.data.name), size: 58)
                    }.buttonStyle(Pop()).accessibilityLabel("Just your letter")
                }
                ForEach(all, id: \.self) { f in
                    Button {
                        withAnimation(.settle) { store.choose(f) }
                    } label: {
                        FaceStamp(.flip(f), size: 58)
                    }.buttonStyle(.plain)
                        .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.drop(f) } } }
                        .accessibilityLabel("Use this picture")
                }
            }.padding(.horizontal, 22).padding(.vertical, 6)
        }.scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment).padding(.horizontal, -22).padding(.top, 20)
    }
    private func swatch(_ b: Flip.Back) -> some View {
        let now = store.data.flip?.back,
            on = now == b || b == .of(store.data.name) && now.map { $0 != .room && !Flip.Back.papers.contains($0) } == true
        return Button {
            store.back(b)
        } label: {
            ZStack {
                if let c = b.color {
                    c
                } else {
                    Color.card; Image(systemName: b == .room ? "photo" : "scissors").font(.system(size: 14)).foregroundStyle(Color.ink)
                }
            }.frame(width: 32, height: 38).overlay(Rectangle().stroke(Color.ink.opacity(0.18), lineWidth: 1)).overlay {
                GreaseRing(on: on, width: 3).padding(-6)
            }.padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(b.name).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func choice(_ t: String, _ i: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: i); Text(t).lineLimit(1).minimumScaleFactor(0.8)
        }.font(.fig(17)).foregroundStyle(Color.ink).padding(
            .horizontal, 10
        ).frame(maxWidth: .infinity, minHeight: 54).overlay(Capsule().stroke(Color.ink, lineWidth: 1.5)).contentShape(Capsule())
    }
    private func use(_ p: PhotosPickerItem) {
        busy = true; trouble = nil
        Task { @MainActor in
            defer { busy = false; picked = nil }
            guard let d = try? await p.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                trouble = "That photo didn't open."; return
            }
            if PostScreen.isMade(d) { trouble = "That one was made by AI. Use a real one."; return }
            // The boxes are measured from 0 to 1. Every picture of you has a face in it, and only one.
            let f = PostScreen.faces(u);
            guard f.count == 1 else { trouble = f.isEmpty ? "We can't see a face in that one." : "Pick one with just you in it."; return }
            let r = CGRect(
                x: f[0].minX * u.size.width, y: f[0].minY * u.size.height, width: f[0].width * u.size.width,
                height: f[0].height * u.size.height)
            if store.data.portrait != nil, let g = u.cgImage, await store.isMe(g) != true {
                trouble = "That doesn't look like you. Try one where your face is clearer."; return
            }
            guard let c = Scissors.crop(u, around: r), let s = await Task.detached(operation: { Scissors.cut([c]) }).value else {
                trouble = "We couldn't cut you out of that one."; return
            }
            withAnimation(.settle) { store.setFlip(s, count: 1, live: false) }
        }
    }
}

/// The face check, then the picture that came out of it.
struct FaceFlow: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    /// So the page around it can get out of the way.
    var showing: Binding<Bool> = .constant(false)
    var done: () -> Void
    /// A new film within a year of the full check is a shorter one, but it has to be the same face.
    private var quick: Bool { store.data.portrait != nil && (store.data.faced ?? .distantPast) > .now.addingTimeInterval(-330 * 86400) }
    /// Whether it's the same person, by the clearest of a few frames.
    private func sure(_ f: [CGImage]) async -> Bool? {
        var any: Bool?
        for g in f { let r = await store.isMe(g); if r == true { return true }; any = any ?? r }
        return any
    }
    @State private var cutting = false
    @State private var show = false
    @State private var missed: String?
    var body: some View {
        ZStack {
            if show {
                VStack(spacing: 0) {
                    Text("This is you.").font(.fig(46)).tracking(-1.9).frame(minHeight: 116, alignment: .bottom).padding(.bottom, 26)
                    if let missed {
                        Text(missed).font(.fig(18, .regular)).multilineTextAlignment(
                            .center
                        ).foregroundStyle(Color.soft).padding(.horizontal, 30).padding(.bottom, 20)
                    }
                    PictureEditor { withAnimation { show = false } }
                    Spacer(minLength: 0)
                    Button("Keep it", action: done).buttonStyle(InkButton()).padding(.horizontal, 22).padding(.bottom, 36)
                }.foregroundStyle(Color.ink).transition(.opacity)
            } else {
                FaceCheckScreen(quick: quick) { u, frames in
                    guard !cutting else { return }; cutting = true
                    let short = quick
                    Task { @MainActor in
                        missed = nil
                        // Nobody gets to put a different face on an account.
                        if store.data.portrait != nil,
                            case let same = await sure([u.cgImage, frames.first, frames.last].compactMap { $0 }), same != true
                        {
                            missed =
                                same == nil
                                ? "We couldn't see your face well enough. Try again with more light."
                                : "That isn't the face this account was made with, so nothing changed."
                            withAnimation { show = true }; cutting = false; return
                        }
                        if !short { store.setPortrait(u); Task { try? await online.sendPortrait() } }
                        let s = await Task.detached(priority: .userInitiated) { Scissors.cut(frames) }.value;
                        missed = s == nil ? "We couldn't cut you out of that. Try again with more light, or use a photo." : nil
                        if let s { store.setFlip(s, count: min(frames.count, Flip.most), live: true) }
                        withAnimation(.easeInOut(duration: 0.6)) { show = true }; cutting = false
                    }
                }.transition(.opacity)
            }
        }
        .onChange(of: show, initial: true) { _, s in showing.wrappedValue = s }
        #if DEBUG
            .onAppear { if Camera.testScreen == "picture" { show = true } }
        #endif
    }
}

/// Your face, small enough for the tab bar.
@MainActor enum TabFace {
    private static var last: (UUID, UIImage)?, back: Flip.Back?
    static func image(_ s: Store) -> UIImage? {
        guard let f = s.data.flip, let id = f.file else { return nil }; if let l = last, l.0 == id, back == f.back { return l.1 }
        guard let g = Reels.load(f, small: true, s).first else { return nil }
        let r = CGRect(x: 0, y: 0, width: 26, height: 31), at = CGRect(x: 0, y: -1, width: 26, height: 32.5)
        let u = UIGraphicsImageRenderer(size: r.size).image { c in
            UIBezierPath(roundedRect: r, cornerRadius: 2).addClip()
            if f.back == .room { UIImage(cgImage: g).draw(in: at); return }
            UIColor(f.paper(s.data.name)).setFill(); c.fill(r)
            UIImage(cgImage: g).draw(in: at)
        }
        .withRenderingMode(.alwaysOriginal)
        last = (id, u); back = f.back; return u
    }
}
