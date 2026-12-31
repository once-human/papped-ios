import SwiftUI

/// Any emoji on the phone's keyboard, one at a time.
struct EmojiKey: UIViewRepresentable {
    var done: (String?) -> Void
    final class Field: UITextField {
        override var textInputContextIdentifier: String? { "" }
        override var textInputMode: UITextInputMode? {
            UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode
        }
    }
    final class Hand: NSObject, UITextFieldDelegate {
        var done: (String?) -> Void, sent = false; init(_ d: @escaping (String?) -> Void) { done = d }
        func textField(_ f: UITextField, shouldChangeCharactersIn r: NSRange, replacementString s: String) -> Bool {
            if s.isEmoji { sent = true; done(s); f.resignFirstResponder() }; return false
        }
        func textFieldDidEndEditing(_ f: UITextField) { if !sent { done(nil) } }
    }
    func makeCoordinator() -> Hand { Hand(done) }
    func makeUIView(context c: Context) -> Field {
        let f = Field(); f.delegate = c.coordinator; f.tintColor = .clear; f.accessibilityLabel = "Pick any emoji"
        DispatchQueue.main.async { f.becomeFirstResponder() }; return f
    }
    func updateUIView(_ v: Field, context: Context) {}
}

/// Something you can stick on a photo, a comment or a message.
enum Mark { case emoji(String), face, art(Flip) }

/// The quick ones, your own face, and a plus for everything else.
struct EmojiStrip: View {
    var chosen: String?
    /// In a chat you can answer with your face alone.
    var face = false
    var pick: (Mark) -> Void
    @State private var more = false
    @Environment(Store.self) private var store
    var body: some View {
        HStack(spacing: 0) {
            ForEach(store.quickMarks, id: \.self) { e in
                Button {
                    choose(.emoji(e))
                } label: {
                    Text(e).font(.system(size: 28)).frame(width: 43, height: 50).background {
                        if chosen == e { Circle().fill(Color.ink.opacity(0.13)) }
                    }
                }.buttonStyle(Pop(by: 1.25))
            }
            if face, store.data.flip != nil {
                Button {
                    pick(.face)
                } label: {
                    FaceStamp(.me, size: 34).frame(width: 46, height: 50)
                }.buttonStyle(Pop()).accessibilityLabel("Your face")
            }
            Button {
                more = true
            } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink).frame(width: 34, height: 34)
                    .background(Color.ink.opacity(0.1), in: Circle()).frame(width: 44, height: 50)
            }.buttonStyle(Pop()).accessibilityLabel("Stickers and more emoji")
        }.padding(.horizontal, 7).glassEffect(.regular, in: .capsule).sheet(isPresented: $more) {
            Reactor { m in
                more = false; choose(m)
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }
    private func choose(_ m: Mark) { if case .emoji(let e) = m { store.used(e) }; pick(m) }
}
/// Everything you can react with: your stickers, your moving pictures, and every emoji.
struct Reactor: View {
    @Environment(Store.self) private var store
    var pick: (Mark) -> Void
    @State private var emoji = false
    @State private var any = false
    var body: some View {
        VStack(spacing: 14) {
            Picking(options: ["Stickers", "Emoji"], on: Binding(get: { emoji ? 1 : 0 }, set: { emoji = $0 == 1 })).padding(.top, 26)
                .padding(
                    .horizontal, 16)
            if emoji {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 4)], spacing: 8) {
                        ForEach(Self.all, id: \.self) { e in
                            Button {
                                pick(.emoji(e))
                            } label: {
                                Text(e).font(.system(size: 32)).frame(width: 46, height: 46)
                            }.buttonStyle(Pop(by: 1.25))
                        }
                    }.padding(.horizontal, 14)
                    Button("Every other emoji") { any = true }.buttonStyle(InkButton()).padding(22)
                }.background {
                    if any {
                        EmojiKey { e in
                            any = false; if let e { pick(.emoji(e)) }
                        }.frame(width: 1, height: 1).opacity(0.02)
                    }
                }
            } else {
                StickerDrawer { pick(.art($0)) }
            }
        }.onPaper()
    }
    static let all = Array(
        "❤️😂😭🔥💀👀🥹😍🥰😘😎🤩🥳😅🤣😊🙃😏😌😴🤤😋🤪😜🤨🧐🤓😐😶🙄😬🫠😳🥺😢😤😡🤬🤯😱😨🥶🥵🤢🤮🤧😈👻👽🤡💩👏🙌🫶👍👎👊🤝🙏💪🤌🫡🤞✌️🤘🖕👋🫣🤭🤫🤦🤷💅🧡💛💚💙💜🖤🤍💔💯✨⭐️⚡️💥🎉🎂🍕🍔🍟🌶🍜☕️🧋🍺🍷🥂🐶🐱🐒🐍🦋🌸🌹🌻🌈☀️🌙🌊🏖🏔✈️🚗🏍🎧🎸📸🎥🏆⚽️🏏🎮💸💊🧿🪩🚩"
    )
    .map(String.init)
}
/// Two or three choices next to each other.
struct Picking: View {
    let options: [String]
    @Binding var on: Int
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, t in
                Button {
                    withAnimation(.snappy(duration: 0.28)) { on = i }
                } label: {
                    Text(t).font(.fig(16)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(on == i ? Color.paper : Color.ink).frame(
                        maxWidth: .infinity, minHeight: 40
                    ).background { if on == i { Capsule().fill(Color.ink).matchedGeometryEffect(id: "on", in: ns) } }.contentShape(
                        Capsule())
                }.buttonStyle(Dips()).accessibilityAddTraits(on == i ? .isSelected : [])
            }
        }.padding(4).background(Color.ink.opacity(0.07), in: Capsule()).feel(.tick, on)
    }
}
/// Gives a little under your thumb and comes back. Emoji do the opposite, and jump up to meet it.
struct Pop: ButtonStyle {
    var by = 0.95
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? by : 1).animation(.spring(duration: 0.24, bounce: by > 1 ? 0.5 : 0.25), value: c.isPressed).feel(
            c.isPressed, on: .press)
    }
}

/// What people stuck on a photo: exactly where they put it, or along the edge if they didn't choose. Lay it over the whole photo.
///
/// Yours comes off when you touch it, and can be dragged somewhere else. Until you've stuck one, there's one waiting, already half off its
/// backing: drag it on, or touch it to choose another.
struct StuckOn: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var size: CGFloat = 46
    /// How far in the row along the edge starts, and how far past the bottom of the photo it hangs.
    var lead: CGFloat = 14, drop: CGFloat = 20
    /// Whether to say what the waiting one is for. Once a page is enough.
    var hint = false
    /// The one you just let go of, which is already on its way down.
    @State private var falling = false
    @State private var open = false
    @State private var lifted: Lifted?
    @State private var rubbed = CGPoint.zero
    /// The corner coming up, before the whole thing lets go. Nothing is the one still on its backing.
    @State private var peel: (of: UUID?, by: Double)?
    @State private var rub = Feel.Drag()
    @State private var hang: DispatchWorkItem?
    @State private var landed = 0
    private static let grip: CGFloat = 38
    private struct Lifted { var mark: Mark, at: CGPoint, from: UUID?, lean = 0.0 }
    var body: some View {
        let all = store.stuck(on: pap).suffix(16), loose = all.filter { $0.spot == nil }.suffix(5)
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                ForEach(all.filter { $0.spot != nil }) { r in
                    if let s = r.spot {
                        stamp(r, g.size).rotationEffect(.degrees(Double((s.x + s.y) % 23) - 11)).position(
                            x: g.size.width * Double(s.x) / 1000, y: g.size.height * Double(s.y) / 1000
                        ).transition(
                            r.byID == store.identity.id
                                ? (falling ? .scale(scale: 1.35) : .identity) : .scale(scale: 1.7).combined(with: .opacity))
                    }
                }
                HStack(spacing: size * 0.04) {
                    ForEach(Array(loose.enumerated()), id: \.element.id) { i, r in
                        stamp(r, g.size).rotationEffect(.degrees([-7, 5, -3, 8, -5][i % 5])).offset(y: [0, 5, -3, 4, 0][i % 5]).transition(
                            .asymmetric(
                                insertion: .scale(scale: 2.1).combined(with: .opacity), removal: .scale(scale: 0.3).combined(with: .opacity)
                            ))
                    }
                    if !store.isMine(pap), store.mine(on: pap) == nil || open { waiting(g.size) }
                }.overlay(alignment: .topLeading) { if open { strip } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, lead).offset(y: drop)
                if let l = lifted {
                    look(l.mark, size * 1.35).rotationEffect(.degrees(l.lean)).shadow(color: .black.opacity(0.4), radius: 14, y: 16)
                        .position(l.at)
                        .allowsHitTesting(false).transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }.animation(.spring(duration: 0.42, bounce: 0.45), value: all.map(\.id))
        }.coordinateSpace(.named(pap.id))
    }

    /// One that's on. Somebody else's opens their page.
    @ViewBuilder private func stamp(_ r: Remark, _ g: CGSize) -> some View {
        if r.byID == store.identity.id {
            face(r).rotation3DEffect(
                .degrees(peel?.of == r.id ? 58 * (peel?.by ?? 0) : 0), axis: (x: 1, y: -0.8, z: 0), anchor: .bottomLeading, perspective: 0.7
            ).modifier(Squash(landed: landed)).contentShape(Rectangle()).opacity(lifted?.from == r.id ? 0 : 1).onTapGesture {
                Feel.play(.peel); withAnimation(.spring(duration: 0.35, bounce: 0.3)) { store.unsay(r) }
            }.highPriorityGesture(carry(r.art?.flip.map(Mark.art) ?? .emoji(r.text), g, r)).accessibilityAddTraits(.isButton)
                .accessibilityLabel(
                    "Yours. Take it off")
        } else {
            WhoButton(id: r.byID, name: r.by) { face(r) }.accessibilityLabel(
                "\(r.by) reacted, \(r.art == nil ? r.text : "with a sticker")")
        }
    }
    @ViewBuilder private func face(_ r: Remark) -> some View {
        if let a = r.art?.flip {
            FaceStamp(.flip(a), size: size * 1.25).overlay(alignment: .bottomTrailing) {
                FaceStamp(r, store, size: size * 0.5).offset(x: 4, y: 2)
            }
        } else {
            FaceStamp(r, store, size: size).overlay(alignment: .bottomTrailing) { emoji(r.text, size) }
        }
    }
    private func emoji(_ t: String, _ s: CGFloat) -> some View {
        Text(t).font(.system(size: s * 0.46)).offset(x: s * 0.12, y: s * 0.08).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
    }
    @ViewBuilder private func look(_ m: Mark, _ s: CGFloat) -> some View {
        switch m {
        case .emoji(let e): FaceStamp(.me, size: s).overlay(alignment: .bottomTrailing) { emoji(e, s) }
        case .art(let f): FaceStamp(.flip(f), size: s * 1.2)
        case .face: FaceStamp(.me, size: s)
        }
    }

    /// Yours, before it's on. One corner is already up.
    private func waiting(_ g: CGSize) -> some View {
        let e = store.quickMarks.first ?? "🔥"
        return HStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(Color.card.opacity(0.55)).overlay {
                    RoundedRectangle(cornerRadius: 2).stroke(Color.ink.opacity(0.4), style: .init(lineWidth: 1.2, dash: [3.5, 3])).padding(
                        3)
                }
                Text(e).font(.system(size: size * 0.52)).frame(width: size * 0.84, height: size).background(
                    Color.card, in: .rect(cornerRadius: 3)
                ).shadow(
                    color: .black.opacity(0.32), radius: 4, x: 3, y: 5
                ).rotation3DEffect(
                    .degrees(open ? 0 : 34 + (peel != nil && peel?.of == nil ? 40 * (peel?.by ?? 0) : 0)), axis: (x: 1, y: -0.8, z: 0),
                    anchor: .bottomLeading, perspective: 0.7
                ).opacity(
                    lifted != nil ? 0 : 1)
            }.frame(width: size * 0.84, height: size).rotationEffect(.degrees(4)).padding(4).contentShape(Rectangle()).onTapGesture {
                Feel.play(.press); withAnimation(.spring(duration: 0.35, bounce: 0.35)) { open.toggle() }
            }.highPriorityGesture(carry(.emoji(e), g, nil)).accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel(
                "Stick something on this")
            // Said until you've done it once.
            if hint, store.data.stuckOnce != true, !open, lifted == nil {
                Text("drag me on").font(.pen(27)).foregroundStyle(Color.card).shadow(color: .black.opacity(0.8), radius: 3).offset(
                    y: -size * 0.42
                ).fixedSize()
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
    private func carry(_ m: Mark, _ g: CGSize, _ r: Remark?) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(pap.id)).onChanged { v in
            // Held above your thumb, so you can see where it's going.
            let p = CGPoint(x: v.location.x, y: v.location.y - size * 0.7)
            if lifted == nil {
                let d = hypot(v.translation.width, v.translation.height)
                guard d > Self.grip else {
                    // The glue holds, harder and harder, until it doesn't.
                    let by = d / Self.grip; peel = (r?.id, by); rub.move(0.2 + 0.75 * by * by, rough: 0.45 + 0.4 * by); return
                }
                rub.stop(); Feel.play(.lift); rubbed = p; open = false;
                withAnimation(.spring(duration: 0.28, bounce: 0.45)) {
                    lifted = .init(mark: m, at: p, from: r?.id); peel = nil
                }
            } else {
                lifted?.at = p; swing(max(-24, min(24, v.velocity.width / 36)))
            }
            if hypot(p.x - rubbed.x, p.y - rubbed.y) > 30 { rubbed = p; Feel.rub() }
        }.onEnded { _ in
            hang?.cancel(); rub.stop()
            guard let l = lifted else {
                if peel != nil { Feel.play(.shut); withAnimation(.spring(duration: 0.3, bounce: 0.4)) { peel = nil } }; return
            }
            guard CGRect(origin: .zero, size: g).insetBy(dx: -12, dy: -12).contains(l.at) else {
                Feel.play(.shut); withAnimation(.spring(duration: 0.35, bounce: 0.3)) { lifted = nil }; return
            }
            let s = Remark.Spot(l.at.x / max(1, g.width), l.at.y / max(1, g.height)); store.data.stuckOnce = true; falling = true
            // Felt when it touches the photo, which is when it flattens.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                Feel.play(.drop); landed += 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { falling = false }
            withAnimation(.spring(duration: 0.26, bounce: 0.15)) {
                if let r { store.move(r, on: pap, to: s) } else if case .emoji(let e) = m { store.stick(e, on: pap, spot: s) }; lifted = nil
            }
        }
    }
    /// It hangs from your finger, so it trails behind and swings when you stop.
    private func swing(_ to: Double) {
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { lifted?.lean = to }
        hang?.cancel()
        let w = DispatchWorkItem { withAnimation(.spring(duration: 0.6, bounce: 0.68)) { lifted?.lean = 0 } }; hang = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: w)
    }
    private var strip: some View {
        EmojiStrip(chosen: store.mine(on: pap)?.text, face: true) { m in
            switch m {
            case .emoji(let e): store.stick(e, on: pap)
            case .art(let f): store.stick(f, on: pap)
            case .face: if let f = store.data.flip { store.stick(f, on: pap) }
            }
            Feel.play(.stick); store.data.stuckOnce = true; withAnimation(.settle) { open = false }
        }.fixedSize().offset(y: -58).transition(.scale(scale: 0.3, anchor: .bottomLeading).combined(with: .opacity))
    }
}
/// Flattens once as it hits the photo, then sits.
private struct Squash: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let landed: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: calm ? 0 : landed) { v, k in
            v.scaleEffect(k)
        } keyframes: { _ in
            KeyframeTrack(\.width) {
                CubicKeyframe(1.14, duration: 0.07); SpringKeyframe(1, duration: 0.35, spring: .init(duration: 0.25, bounce: 0.4))
            }
            KeyframeTrack(\.height) {
                CubicKeyframe(0.84, duration: 0.07); SpringKeyframe(1, duration: 0.35, spring: .init(duration: 0.25, bounce: 0.4))
            }
        }
    }
}
/// Two taps anywhere on a photo slaps your face on it, right there, with whatever you reach for most.
struct Slap: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    let pap: Pap
    var tap: () -> Void
    @State private var beat = 0
    @State private var mark = "🔥"
    @State private var at = CGPoint.zero
    @State private var size = CGSize(width: 1, height: 1)
    @State private var sending = false
    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).onGeometryChange(for: CGSize.self) {
            $0.size
        } action: {
            size = $0
        }.onTapGesture(count: 2) { p in
            guard !store.isMine(pap) else { Feel.play(.no); return }
            at = p; mark = store.quickMarks.first ?? "🔥"; beat += 1
            Task { @MainActor in
                // Felt when it lands, not when it's thrown.
                try? await Task.sleep(for: .milliseconds(calm ? 0 : 170)); Feel.play(.drop)
                try? await Task.sleep(for: .milliseconds(calm ? 0 : 160));
                store.stick(mark, on: pap, spot: .init(p.x / size.width, p.y / size.height))
                store.data.stuckOnce = true
            }
        }.onTapGesture {
            Feel.play(.press); tap()
        }.overlay {
            FaceStamp(.me, size: 96).overlay(alignment: .bottomTrailing) { Text(mark).font(.system(size: 44)).offset(x: 13, y: 8) }
                .keyframeAnimator(initialValue: Land(), trigger: beat) { v, k in
                    v.scaleEffect(k.size).rotationEffect(.degrees(k.turn)).opacity(calm ? 0 : k.seen).shadow(
                        color: .black.opacity(0.35), radius: 4 + max(0, k.size - 1) * 26, y: 3 + max(0, k.size - 1) * 30)
                } keyframes: { _ in
                    // Thrown from in front of the photo. It lands, and shrinks into the one that stays.
                    KeyframeTrack(\.size) {
                        MoveKeyframe(2.3); CubicKeyframe(0.94, duration: 0.2); CubicKeyframe(0.56, duration: 0.24)
                    }
                    KeyframeTrack(\.turn) {
                        MoveKeyframe(16); CubicKeyframe(-7, duration: 0.2); LinearKeyframe(-4, duration: 0.24)
                    }
                    KeyframeTrack(\.seen) {
                        MoveKeyframe(0); LinearKeyframe(1, duration: 0.1); LinearKeyframe(1, duration: 0.24);
                        CubicKeyframe(0, duration: 0.12)
                    }
                }.position(at).allowsHitTesting(false)
        }.contextMenu {
            Button("Send to a friend", systemImage: "paperplane") { sending = true }
        }.sheet(isPresented: $sending) { SendSheet { store.say("", to: $0.id, about: pap.id) } }
    }
    private struct Land { var size = 1.0, turn = 0.0, seen = 0.0 }
}

/// The last couple of things people said, under a photo in the feed.
struct Chatter: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pap: Pap
    var ink = Color.ink
    var body: some View {
        let all = store.said(on: pap).filter { $0.re == nil }, n = store.said(on: pap).count
        VStack(alignment: .leading, spacing: 9) {
            ForEach(all.suffix(2)) { r in
                HStack(alignment: .center, spacing: 9) {
                    WhoButton(id: r.byID, name: r.by) { FaceStamp(r, store, size: 28) }
                    (Text(r.byID == store.identity.id ? "You  " : r.by + "  ").font(.fig(15, .semibold))
                        + Text(r.text).font(.fig(16, .regular))).lineLimit(2)
                }.transition(.move(edge: .leading).combined(with: .opacity))
            }
            HStack(spacing: 9) {
                FaceStamp(.me, size: 28)
                Text(n > 2 ? "Say something, or see all \(n)" : "Say something").font(.fig(16, .regular)).opacity(ink == .ink ? 0.7 : 0.9)
                Spacer(minLength: 0)
            }
        }.foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()).onTapGesture {
            Feel.play(.press); router.go(.pap(pap))
        }
        .accessibilityAddTraits(.isButton).padding(.top, 6)
    }
}
