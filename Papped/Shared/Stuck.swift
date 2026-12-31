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
        }.padding(4).background(Color.ink.opacity(0.07), in: Capsule()).sensoryFeedback(.selection, trigger: on)
    }
}
/// Squashes under your thumb and springs back.
struct Pop: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 1.2 : 1).animation(.spring(duration: 0.28, bounce: 0.6), value: c.isPressed)
    }
}

/// People's faces, slapped onto the edge of a photo with what they thought of it. A sticker takes the place of the face.
struct StuckOn: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var size: CGFloat = 46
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
        }.animation(.spring(duration: 0.42, bounce: 0.45), value: all.map(\.id))
    }
}
/// What you can do with a photo, in a row under it: like it, talk about it, send it, say who's in it, or stick something on it.
struct PapActions: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pap: Pap
    var ink = Color.ink
    /// What the speech bubble does on the post's own page.
    var talk: (() -> Void)?
    @State private var open = false
    @State private var sending = false
    @State private var tagging = false
    var body: some View {
        let mine = store.isMine(pap), my = store.mine(on: pap), liked = my?.text == "❤️", n = store.said(on: pap).count
        HStack(spacing: 2) {
            if !mine {
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.5)) { store.stick("❤️", on: pap) }
                } label: {
                    icon(liked ? "heart.fill" : "heart").foregroundStyle(liked ? (ink == .ink ? Color.flashRed : ink) : ink).symbolEffect(
                        .bounce, value: liked)
                }.buttonStyle(Pop()).accessibilityLabel(liked ? "Unlike" : "Like")
            }
            Button {
                if let talk { talk() } else { router.go(.pap(pap)) }
            } label: {
                HStack(spacing: 0) {
                    icon("bubble.right");
                    if n > 0 { Text("\(n)").font(.fig(16)).monospacedDigit().padding(.leading, -5).padding(.trailing, 6) }
                }
            }.buttonStyle(Pop()).accessibilityLabel(n == 1 ? "1 comment" : "\(n) comments")
            Button {
                sending = true
            } label: {
                icon("paperplane")
            }.buttonStyle(Pop()).accessibilityLabel("Send to a friend")
            if pap.posted, pap.asset == nil {
                Button {
                    tagging = true
                } label: {
                    icon("person.crop.square.badge.plus", 21)
                }.buttonStyle(Pop()).accessibilityLabel("Who's in this?")
            }
            Spacer(minLength: 0)
            if !mine {
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.35)) { open.toggle() }
                } label: {
                    if let a = my?.art?.flip {
                        FaceStamp(.flip(a), size: 34).frame(width: 46, height: 46)
                    } else if let my, !liked {
                        Text(my.text).font(.system(size: 26)).frame(width: 46, height: 46)
                    } else {
                        icon("face.smiling")
                    }
                }.buttonStyle(Pop()).accessibilityLabel("React with a sticker or emoji")
            }
        }.foregroundStyle(ink).padding(.leading, -11).padding(.trailing, -9).overlay(alignment: .bottomTrailing) {
            if open {
                EmojiStrip(chosen: my?.text) { m in
                    switch m {
                    case .emoji(let e): store.stick(e, on: pap)
                    case .art(let f): store.stick(f, on: pap)
                    case .face: if let f = store.data.flip { store.stick(f, on: pap) }
                    }
                    withAnimation(.settle) { open = false }
                }.fixedSize().offset(x: 6, y: -50).transition(.scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }.zIndex(open ? 5 : 1).sensoryFeedback(.impact(weight: .medium), trigger: my?.id)
            .sheet(isPresented: $sending) {
                SendSheet { store.say("", to: $0.id, about: pap.id) }
            }.sheet(isPresented: $tagging) { TagSheet(pap: pap) }
    }
    private func icon(_ n: String, _ s: CGFloat = 23) -> some View {
        Image(systemName: n).font(.system(size: s, weight: .medium)).frame(width: 46, height: 46).contentShape(Rectangle())
    }
}
/// Two taps on a photo: a heart, big, for a moment.
struct HeartBurst: ViewModifier {
    @Environment(Store.self) private var store
    let pap: Pap
    var tap: () -> Void
    @State private var beat = 0
    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).onTapGesture(count: 2) {
            guard !store.isMine(pap) else { return }; beat += 1; if store.mine(on: pap)?.text != "❤️" { store.stick("❤️", on: pap) }
        }.onTapGesture(perform: tap).overlay {
            Image(systemName: "heart.fill").font(.system(size: 110)).foregroundStyle(Color.flashRed).shadow(
                color: .black.opacity(0.3), radius: 10
            )
            .keyframeAnimator(initialValue: 0.0, trigger: beat) { v, k in
                v.scaleEffect(0.5 + k * 0.6).rotationEffect(.degrees(-8)).opacity(min(1, k * 1.6))
            } keyframes: { _ in
                SpringKeyframe(1.0, duration: 0.35, spring: .bouncy); LinearKeyframe(1.0, duration: 0.25);
                CubicKeyframe(0.0, duration: 0.22)
            }.allowsHitTesting(false)
        }.sensoryFeedback(.impact, trigger: beat)
    }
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
