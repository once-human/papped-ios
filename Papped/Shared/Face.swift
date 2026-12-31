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

/// Somebody's picture, wherever their name is: just them, or them coming out of a postcard that's too small for them. Without a picture, their
/// first letter.
struct FaceStamp: View {
    enum Who: Hashable { case me, friend(Friend), name(String), letter(String), flip(Flip) }
    @Environment(Store.self) private var store
    let who: Who
    var size: CGFloat = 54
    init(friend: Friend, size: CGFloat = 54) { who = .friend(friend); self.size = size }
    init(_ who: Who, size: CGFloat = 54) { self.who = who; self.size = size }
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
                FlipView(flip: f, width: size).aspectRatio(0.8, contentMode: .fit)
            } else if let f = s.flip, f.file != nil {
                switch f.back {
                case .room:
                    FlipView(flip: f, width: size).aspectRatio(0.8, contentMode: .fill).frame(
                        width: size - edge * 2, height: h - edge - size * 0.085
                    )
                    .clipped().padding([.horizontal, .top], edge).padding(.bottom, size * 0.085).background(Color.card).shadow(
                        color: .ink.opacity(0.25), radius: 2, y: 1)
                case .none:
                    // Shoulders end in a curve, because a straight line across somebody looks like a mistake.
                    FlipView(flip: f, width: size).frame(width: size * 1.06, height: size * 1.325).frame(width: size, alignment: .bottom)
                        .clipShape(Bust())
                default: postcard(f, s.name)
                }
            } else {
                let c = Flip.Back.of(s.name)
                ZStack {
                    c.color
                    Text(s.name.prefix(1)).font(.pen(size * 0.72)).foregroundStyle([.red, .blue].contains(c) ? Color.card : Color.ink)
                }.frame(width: size * 0.86 - edge * 2, height: size * 1.02 - edge * 2).clipped().padding(edge).background(Color.card)
                    .shadow(
                        color: .ink.opacity(0.25), radius: 2, y: 1)
            }
        }.frame(width: size, height: h, alignment: .bottom).contentShape(Rectangle()).accessibilityHidden(true)
    }
    /// A postcard that only comes up to their eyes. They're in front of its sides and behind its bottom edge.
    private func postcard(_ f: Flip, _ name: String) -> some View {
        let w = size * 0.84, h = size * 0.8, edge = max(1.5, size * 0.045), rim = size * 0.09
        return ZStack(alignment: .bottom) {
            f.paper(name).overlay(LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)).padding(
                [.horizontal, .top], edge
            ).padding(.bottom, rim).background(Color.card).frame(width: w, height: h).shadow(color: .ink.opacity(0.28), radius: 2, y: 1)
            FlipView(flip: f, width: size).frame(width: size * 1.02, height: size * 1.275).clipShape(
                PopOut(
                    card: w - edge * 2, chin: f.chin ?? 0.52, hands: f.hands ?? 0, sides: f.sides ?? [1, 0],
                    top: 1 - (h - rim) / (size * 1.275))
            )
            .padding(.bottom, rim)
            Color.card.frame(width: w, height: rim)
        }
    }
}

/// Somebody in front of a postcard. Over its top there's room for all their hair. Down its sides only their head may lean out, and by the
/// chin everything is back inside, so no shoulder or arm ever hangs over the edge.
struct PopOut: Shape {
    let card: CGFloat
    /// How far down their chin is, from 0 to 1.
    let chin: Double
    /// A side with a hand up on it gets only the head's width above the card too.
    let hands: Int
    /// How far left and right the head goes.
    let sides: [Double]
    /// How far down the card starts.
    let top: Double
    func path(in r: CGRect) -> Path {
        let l = r.midX - card / 2, e = r.midX + card / 2, t = r.width * 0.24
        let hl = sides.count == 2 ? min(l, max(r.minX, r.minX + r.width * sides[0])) : l
        let hr = sides.count == 2 ? max(e, min(r.maxX, r.minX + r.width * sides[1])) : e
        let a = hands & 1 != 0 ? hl : r.minX, b = hands & 2 != 0 ? hr : r.maxX, y = r.height * min(0.8, max(0.42, chin))
        let one = r.minY + r.height * (top - 0.04), two = r.minY + r.height * (top + 0.01)
        let three = max(two, r.minY + y - r.height * 0.06), four = max(three, r.minY + y)
        return Path { p in
            func bend(_ x: CGFloat, _ from: CGFloat, _ to: CGFloat, _ was: CGFloat, up: Bool = false) {
                let m = (from + to) / 2
                p.addCurve(to: CGPoint(x: x, y: up ? from : to), control1: CGPoint(x: was, y: m), control2: CGPoint(x: x, y: m))
            }
            p.move(to: CGPoint(x: a, y: r.minY + t))
            p.addQuadCurve(to: CGPoint(x: a + t, y: r.minY), control: CGPoint(x: a, y: r.minY))
            p.addLine(to: CGPoint(x: b - t, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: b, y: r.minY + t), control: CGPoint(x: b, y: r.minY))
            p.addLine(to: CGPoint(x: b, y: one)); bend(hr, one, two, b)
            p.addLine(to: CGPoint(x: hr, y: three)); bend(e, three, four, hr)
            p.addLine(to: CGPoint(x: e, y: r.maxY)); p.addLine(to: CGPoint(x: l, y: r.maxY)); p.addLine(to: CGPoint(x: l, y: four))
            bend(hl, three, four, l, up: true); p.addLine(to: CGPoint(x: hl, y: two)); bend(a, one, two, hl, up: true)
            p.closeSubpath()
        }
    }
}
/// Straight sides and a round bottom. The top corners are only seen when somebody was so close to the camera that they didn't fit.
private struct Bust: Shape {
    func path(in r: CGRect) -> Path {
        let c = r.width * 0.42, t = r.width * 0.24
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY + t))
            p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + t), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
            p.addCurve(
                to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.maxY - c * 0.4),
                control2: CGPoint(x: r.maxX - r.width * 0.2, y: r.maxY))
            p.addCurve(
                to: CGPoint(x: r.minX, y: r.maxY - c), control1: CGPoint(x: r.minX + r.width * 0.2, y: r.maxY),
                control2: CGPoint(x: r.minX, y: r.maxY - c * 0.4))
            p.closeSubpath()
        }
    }
}

/// Your picture: what's behind you, and ways to get a new one.
struct PictureEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var filming = false
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var trouble: String?
    var body: some View {
        VStack(spacing: 0) {
            FaceStamp(.me, size: min(220, screen.size.height * 0.24)).rotationEffect(.degrees(-1.5)).overlay {
                if busy { ProgressView().controlSize(.large) }
            }
            .animation(.settle, value: store.data.flip)
            shelf(store.data.flips ?? [])
            if store.data.flip != nil {
                HStack(spacing: 9) { ForEach([Flip.Back.none] + Flip.Back.papers + [.room], id: \.self, content: swatch) }.padding(.top, 22)
            }
            HStack(spacing: 10) {
                Button {
                    filming = true
                } label: {
                    choice("Film a new one", "video")
                }
                PhotosPicker(selection: $picked, matching: .images) { choice("Use a photo", "photo") }
            }.buttonStyle(Dips()).padding(.top, 18).disabled(busy)
            if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil).multilineTextAlignment(.center).padding(.top, 14) }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).frame(maxWidth: .infinity)
            .onChange(of: picked) { _, p in if let p { use(p) } }.fullScreenCover(isPresented: $filming) { FilmScreen() }
    }
    /// Your letter, and the pictures you kept. Tap to wear one, hold to delete it.
    private func shelf(_ all: [Flip]) -> some View {
        Sideways {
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
                    }.buttonStyle(Dips())
                        .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.drop(f) } } }
                        .accessibilityLabel("Use this picture")
                }
            }.padding(.horizontal, 22).padding(.vertical, 6)
        }.scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment).padding(.horizontal, -22).padding(.top, 20)
    }
    private func swatch(_ b: Flip.Back) -> some View {
        let now = store.data.flip?.back, on = now == b || b == .of(store.data.name) && now == .black
        return Button {
            store.back(b)
        } label: {
            ZStack {
                if let c = b.color {
                    c
                } else {
                    Color.card; Image(systemName: b == .room ? "photo" : "person.fill").font(.system(size: 14)).foregroundStyle(Color.ink)
                }
            }.frame(width: 32, height: 38).overlay(Rectangle().stroke(Color.ink.opacity(0.18), lineWidth: 1)).overlay {
                GreaseRing(on: on, width: 3).padding(-6)
            }.padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(Dips()).accessibilityLabel(b.name).accessibilityAddTraits(on ? .isSelected : [])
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
            guard let d = try? await p.loadTransferable(type: Data.self),
                let u = await Task.detached(operation: { UIImage(data: d).flatMap { Negative.save($0)?.0 } }).value
            else {
                trouble = "That photo didn’t open."; return
            }
            if PostScreen.isMade(d) { trouble = "That one was made by AI. Use a real one."; return }
            // The boxes are measured from 0 to 1. Every picture of you has a face in it, and only one.
            let f = await Task.detached { PostScreen.faces(u) }.value;
            guard f.count == 1 else { trouble = f.isEmpty ? "We can’t see a face in that one." : "Pick one with just you in it."; return }
            let r = CGRect(
                x: f[0].minX * u.size.width, y: f[0].minY * u.size.height, width: f[0].width * u.size.width,
                height: f[0].height * u.size.height)
            if store.data.portrait != nil, let g = u.cgImage, await store.isMe(g) != true {
                trouble = "That doesn’t look like you. Try one where your face is clearer."; return
            }
            guard let c = Scissors.crop(u, around: r), let s = await Task.detached(operation: { Scissors.cut([c]) }).value else {
                trouble = "We couldn’t cut you out of that one."; return
            }
            withAnimation(.settle) { store.setFlip(s, count: 1, live: false) }
        }
    }
}

/// The face check: is there a real person here, and is it still the same one? After signing up, it goes on to choosing a picture, which is
/// a separate thing.
struct FaceFlow: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    /// So the page around it can get out of the way.
    var showing: Binding<Bool> = .constant(false)
    /// Just the check, for somebody who already has an account.
    var only = false
    var done: () -> Void
    @State private var busy = false
    @State private var show = false
    @State private var missed: String?
    var body: some View {
        ZStack {
            if show {
                VStack(spacing: 0) {
                    Text(missed == nil ? (only ? "It’s you." : "Now your\npicture.") : "Hm.").font(.fig(46)).tracking(-1.9).lineHeight(
                        .multiple(factor: 0.98)
                    )
                    .multilineTextAlignment(.center).frame(minHeight: 116, alignment: .bottom).padding(.bottom, only ? 16 : 40)
                    if missed != nil || only {
                        Text(missed ?? "Checked. You’re done.").font(.fig(19, .regular)).multilineTextAlignment(.center)
                            .foregroundStyle(
                                Color.soft
                            ).padding(.horizontal, 34)
                    } else {
                        PictureEditor()
                    }
                    Spacer(minLength: 16)
                    if missed != nil {
                        Button("Try again") {
                            missed = nil; withAnimation { show = false }
                        }.buttonStyle(InkButton()).padding(.horizontal, 22).padding(.bottom, 36)
                    } else {
                        Button(only ? "Done" : store.data.flip == nil ? "Just my letter for now" : "That’s the one", action: done)
                            .buttonStyle(
                                InkButton()
                            ).padding(.horizontal, 22).padding(.bottom, 36)
                    }
                }.foregroundStyle(Color.ink).transition(.opacity)
            } else {
                FaceCheckScreen { u in
                    guard !busy else { return }; busy = true
                    Task { @MainActor in
                        defer { busy = false }
                        // Nobody gets to put a different face on an account.
                        if store.data.portrait != nil, let g = u.cgImage, case let same = await store.isMe(g), same != true {
                            missed =
                                same == nil
                                ? "We couldn’t see your face well enough. Try again with more light."
                                : "That isn’t the face this account was made with, so nothing changed."
                            withAnimation { show = true }; return
                        }
                        store.setPortrait(u); Task { try? await online.sendPicture(MenuFace.still(store)) }
                        withAnimation(.easeInOut(duration: 0.6)) { show = true }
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
