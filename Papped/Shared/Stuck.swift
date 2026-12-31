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
                }.buttonStyle(Pop())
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
                            }.buttonStyle(Pop())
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
        }.background(Color.paper.ignoresSafeArea())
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
                }.buttonStyle(.plain).accessibilityAddTraits(on == i ? .isSelected : [])
            }
        }.padding(4).background(Color.ink.opacity(0.07), in: Capsule()).feel(.tick, on)
    }
}
/// Squashes under your thumb and springs back.
struct Pop: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 1.2 : 1).animation(.spring(duration: 0.28, bounce: 0.6), value: c.isPressed).feel(
            c.isPressed, on: .press)
    }
}

/// People's faces, slapped onto the edge of a photo with what they thought of it. A sticker takes the place of the face.
/// There's an empty place at the end for yours.
struct StuckOn: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var size: CGFloat = 46
    @State private var open = false
    var body: some View {
        let all = store.stuck(on: pap).suffix(5)
        HStack(spacing: size * 0.04) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, r in
                WhoButton(id: r.byID, name: r.by) {
                    Group {
                        if let a = r.art?.flip {
                            FaceStamp(.flip(a), size: size * 1.25).overlay(alignment: .bottomTrailing) {
                                FaceStamp(r, store, size: size * 0.5).offset(x: 4, y: 2)
                            }
                        } else {
                            FaceStamp(r, store, size: size).overlay(alignment: .bottomTrailing) {
                                Text(r.text).font(.system(size: size * 0.46)).offset(x: size * 0.12, y: size * 0.08).shadow(
                                    color: .black.opacity(0.25), radius: 1, y: 1)
                            }
                        }
                    }.rotationEffect(.degrees([-7, 5, -3, 8, -5][i % 5]))
                }.accessibilityLabel("\(r.by) reacted, \(r.art == nil ? r.text : "with a sticker")").offset(y: [0, 5, -3, 4, 0][i % 5])
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 2.1).combined(with: .opacity), removal: .scale(scale: 0.3).combined(with: .opacity)))
            }
            if !store.isMine(pap) { place }
        }.animation(.spring(duration: 0.42, bounce: 0.45), value: all.map(\.id)).overlay(alignment: .topLeading) {
            if open {
                EmojiStrip(chosen: store.mine(on: pap)?.text, face: true) { m in
                    switch m {
                    case .emoji(let e): store.stick(e, on: pap)
                    case .art(let f): store.stick(f, on: pap)
                    case .face: if let f = store.data.flip { store.stick(f, on: pap) }
                    }
                    withAnimation(.settle) { open = false }
                }.fixedSize().offset(y: -58).transition(.scale(scale: 0.3, anchor: .bottomLeading).combined(with: .opacity))
            }
        }.feel(store.mine(on: pap) != nil, on: .stick, off: .peel)
    }
    /// Where yours goes: the outline of a print. Once it's taken, a small smile to change it.
    private var place: some View {
        let taken = store.mine(on: pap) != nil
        return Button {
            withAnimation(.spring(duration: 0.35, bounce: 0.35)) { open.toggle() }
        } label: {
            Image(systemName: open ? "xmark" : "plus").font(.system(size: size * 0.3, weight: .semibold)).foregroundStyle(Color.ink)
                .contentTransition(.symbolEffect(.replace)).frame(
                    width: size * (taken ? 0.6 : 0.78), height: size * (taken ? 0.6 : 0.94)
                ).background(Color.card.opacity(0.94), in: .rect(cornerRadius: taken ? size : 3)).overlay {
                    if !taken {
                        RoundedRectangle(cornerRadius: 1).stroke(Color.ink.opacity(0.35), style: .init(lineWidth: 1.2, dash: [3.5, 3]))
                            .padding(4)
                    }
                }.shadow(color: .ink.opacity(0.25), radius: 2, y: 1).rotationEffect(.degrees(4)).padding(4).contentShape(Rectangle())
        }.buttonStyle(Pop()).accessibilityLabel("Stick something on this")
    }
}
/// Two taps on a photo slaps your face on it, with whatever you reach for most. Two more takes it off.
struct Slap: ViewModifier {
    @Environment(Store.self) private var store
    let pap: Pap
    var tap: () -> Void
    @State private var beat = 0
    @State private var mark = "🔥"
    @State private var sending = false
    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).onTapGesture(count: 2) {
            guard !store.isMine(pap) else { return }
            if let my = store.mine(on: pap) { withAnimation(.settle) { store.unsay(my) }; return }
            mark = store.quickMarks.first ?? "🔥"; beat += 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(330)); if store.mine(on: pap) == nil { store.stick(mark, on: pap) }
            }
        }.onTapGesture(perform: tap).overlay {
            FaceStamp(.me, size: 116).overlay(alignment: .bottomTrailing) { Text(mark).font(.system(size: 54)).offset(x: 16, y: 10) }
                .keyframeAnimator(initialValue: Land(), trigger: beat) { v, k in
                    v.scaleEffect(k.size).rotationEffect(.degrees(k.turn)).opacity(k.seen).shadow(
                        color: .black.opacity(0.35), radius: 4 + (k.size - 1) * 26, y: 3 + (k.size - 1) * 30)
                } keyframes: { _ in
                    // Thrown from in front of the photo, lands, and stays a moment.
                    KeyframeTrack(\.size) {
                        MoveKeyframe(2.3); CubicKeyframe(0.94, duration: 0.2); SpringKeyframe(1, duration: 0.3, spring: .bouncy);
                        CubicKeyframe(0.5, duration: 0.2)
                    }
                    KeyframeTrack(\.turn) {
                        MoveKeyframe(16); CubicKeyframe(-7, duration: 0.2); LinearKeyframe(-7, duration: 0.5)
                    }
                    KeyframeTrack(\.seen) {
                        MoveKeyframe(0); LinearKeyframe(1, duration: 0.1); LinearKeyframe(1, duration: 0.42);
                        CubicKeyframe(0, duration: 0.18)
                    }
                }.allowsHitTesting(false)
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
                Text(n > 2 ? "Say something, or see all \(n)" : "Say something").font(.fig(16, .regular)).opacity(0.6)
                Spacer(minLength: 0)
            }
        }.foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture {
            router.go(.pap(pap))
        }
        .accessibilityAddTraits(.isButton).padding(.top, 6)
    }
}
