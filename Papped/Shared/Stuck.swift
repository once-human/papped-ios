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

/// The quick ones, your own face, and a plus for everything else.
struct EmojiStrip: View {
    var chosen: String?
    /// In a chat you can answer with your face alone.
    var face = false
    var pick: (String) -> Void
    @State private var any = false
    @Environment(Store.self) private var store
    var body: some View {
        let quick = store.quickMarks
        HStack(spacing: 0) {
            ForEach(quick, id: \.self) { e in
                Button {
                    choose(e)
                } label: {
                    Text(e).font(.system(size: 28)).frame(width: 43, height: 50).background {
                        if chosen == e { Circle().fill(Color.ink.opacity(0.13)) }
                    }
                }.buttonStyle(Pop())
            }
            if face, store.data.flip != nil {
                Button {
                    pick("face")
                } label: {
                    FaceStamp(.me, size: 34, lively: true).frame(width: 46, height: 50)
                }.buttonStyle(Pop()).accessibilityLabel("Your face")
            }
            Button {
                any = true
            } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink).frame(width: 34, height: 34)
                    .background(Color.ink.opacity(0.1), in: Circle())
                    .frame(width: 44, height: 50)
            }.buttonStyle(Pop()).accessibilityLabel("Any emoji")
        }.padding(.horizontal, 7).glassEffect(.regular, in: .capsule)
            .background {
                if any {
                    EmojiKey { e in
                        any = false; if let e { choose(e) }
                    }.frame(width: 1, height: 1).opacity(0.02)
                }
            }
    }
    private func choose(_ e: String) { store.used(e); pick(e) }
}
/// Squashes under your thumb and springs back.
struct Pop: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 1.35 : 1).animation(.spring(duration: 0.28, bounce: 0.6), value: c.isPressed)
    }
}

/// People's faces, slapped onto the edge of a photo with what they thought of it.
struct StuckOn: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var size: CGFloat = 46
    var body: some View {
        let all = store.stuck(on: pap).suffix(5)
        HStack(spacing: size * 0.04) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, r in
                FaceStamp(r, store, size: size).overlay(alignment: .bottomTrailing) {
                    Text(r.text).font(.system(size: size * 0.46)).offset(x: size * 0.12, y: size * 0.08).shadow(
                        color: .black.opacity(0.25), radius: 1, y: 1)
                }.rotationEffect(.degrees([-7, 5, -3, 8, -5][i % 5])).offset(y: [0, 5, -3, 4, 0][i % 5])
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 2.1).combined(with: .opacity), removal: .scale(scale: 0.3).combined(with: .opacity)))
            }
        }.animation(.spring(duration: 0.42, bounce: 0.45), value: all.map(\.id)).allowsHitTesting(false).accessibilityElement(
            children: .ignore
        )
        .accessibilityLabel(all.map { "\($0.by) \($0.text)" }.joined(separator: ", "))
    }
}
/// Sticks your face on a photo.
struct StickButton: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var ink = Color.ink
    @State private var open = false
    var body: some View {
        let mine = store.mine(on: pap)
        Button {
            withAnimation(.spring(duration: 0.35, bounce: 0.35)) { open.toggle() }
        } label: {
            Group {
                if let mine {
                    Text(mine.text).font(.system(size: 27))
                } else {
                    Image(systemName: "face.smiling").font(.system(size: 25, weight: .regular)).foregroundStyle(ink.opacity(0.75))
                }
            }.frame(width: 48, height: 48).contentShape(Rectangle())
        }.buttonStyle(Pop()).accessibilityLabel(mine == nil ? "React" : "Your reaction, \(mine!.text)")
            .overlay(alignment: .bottomTrailing) {
                if open {
                    EmojiStrip(chosen: mine?.text) { e in
                        store.stick(e, on: pap); withAnimation(.settle) { open = false }
                    }.fixedSize().offset(y: -50).transition(.scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }.sensoryFeedback(.impact(weight: .medium), trigger: mine?.text)
    }
}

/// A small paper note with a tail, for what somebody said.
struct Said: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 7), cornerRadius: 14)
        p.move(to: CGPoint(x: r.midX - 7, y: r.maxY - 8)); p.addLine(to: CGPoint(x: r.midX - 1, y: r.maxY));
        p.addLine(to: CGPoint(x: r.midX + 7, y: r.maxY - 8)); return p
    }
}
/// Everyone you know in a row, moving, each with the last thing they said or did.
struct Around: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        let all = store.moments
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Right now").font(.fig(32)).tracking(-0.9).foregroundStyle(Color.ink).padding(.horizontal, 22)
                ScrollView(.horizontal) {
                    HStack(alignment: .bottom, spacing: 16) {
                        ForEach(Array(all.prefix(20).enumerated()), id: \.element.id) { i, m in person(m, i) }
                        Button {
                            router.adder = .init()
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: "plus").font(.system(size: 24, weight: .medium)).frame(width: 76, height: 84).overlay(
                                    Ring().stroke(Color.ink, style: .init(lineWidth: 2, dash: [6, 6])))
                                Text("Add").font(.fig(15))
                            }.foregroundStyle(Color.ink)
                        }.buttonStyle(Pop()).accessibilityLabel("Add a friend")
                    }.padding(.horizontal, 22).padding(.vertical, 10)
                }.scrollIndicators(.hidden)
            }.padding(.top, 30).padding(.bottom, 34)
        }
    }
    private func person(_ m: Moment, _ i: Int) -> some View {
        Button {
            switch m.to {
            case .chat: if let f = m.friend { router.go(.chat(f.id)) }
            case .post(let p): router.go(.pap(p))
            }
        } label: {
            VStack(spacing: 13) {
                Text(m.words).font(.fig(14)).lineLimit(2).multilineTextAlignment(.center).foregroundStyle(m.new ? Color.card : .ink)
                    .padding(
                        .horizontal, 11
                    ).padding(.top, 7).padding(.bottom, 14).frame(maxWidth: 122).background(m.new ? Color.flashRed : .card, in: Said())
                    .shadow(color: .ink.opacity(0.16), radius: 3, y: 2).rotationEffect(.degrees(i % 2 == 0 ? -2 : 2)).fixedSize(
                        horizontal: false, vertical: true)
                FaceStamp(m.friend.map(FaceStamp.Who.friend) ?? .name(m.who), size: 78, lively: i < 5)
                Text(m.who).font(.fig(15)).foregroundStyle(Color.ink).lineLimit(1)
            }.frame(minWidth: 84)
        }.buttonStyle(Pop()).floatIn(Double(i) * 0.05).accessibilityElement(children: .ignore).accessibilityLabel("\(m.who): \(m.words)")
            .accessibilityAddTraits(.isButton)
    }
}
/// The last couple of things people said, under a photo in the feed.
struct Chatter: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pap: Pap
    var ink = Color.ink
    var body: some View {
        let all = store.said(on: pap)
        VStack(alignment: .leading, spacing: 9) {
            ForEach(all.suffix(2)) { r in
                HStack(alignment: .center, spacing: 9) {
                    FaceStamp(r, store, size: 28)
                    (Text(r.byID == store.identity.id ? "You  " : r.by + "  ").font(.fig(15, .semibold))
                        + Text(r.text).font(.fig(16, .regular))).lineLimit(2)
                }.transition(.move(edge: .leading).combined(with: .opacity))
            }
            HStack(spacing: 9) {
                FaceStamp(.me, size: 28)
                Text(all.count > 2 ? "Say something, or see all \(all.count)" : "Say something").font(.fig(16, .regular)).opacity(0.6)
                Spacer(minLength: 0)
            }
        }.foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture {
            router.go(.pap(pap))
        }
        .accessibilityAddTraits(.isButton).padding(.top, 14)
    }
}
