import MessageUI
import SwiftUI

/// Welcome, your number, your name, then your face. Each step does one thing, and says why it's asking.
struct SignUp: View {
    enum Step { case welcome, phone, name, face, line, back }
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(\.screen) private var screen
    var start = Step.welcome
    /// Set when somebody who's already here is finishing what they skipped.
    var close: (() -> Void)?
    /// Called once everything's in place. True when they only want to look around.
    var done: (Bool) -> Void
    /// The face check is over and their picture is on screen.
    @State private var pictured = false
    @State private var step = Step.welcome
    @State private var name = ""
    @State private var username = ""
    @State private var adult = false
    @State private var free: Bool?
    @State private var text: Online.Text?
    @State private var composing = false
    @State private var waiting = false
    @State private var busy = false
    @State private var trouble: String?
    @State private var place = ""
    @FocusState private var focus: Field?
    private enum Field { case name, username, place }

    var body: some View {
        Page {
            ZStack(alignment: .top) {
                Color.paper
                switch step {
                case .welcome: Welcome().transition(.opacity)
                case .phone: phone.transition(.opacity)
                case .name: pass.transition(.opacity)
                case .face:
                    FaceFlow(showing: $pictured) { next() }.padding(.top, screen.top + 26).transition(.opacity)
                case .line: queue.transition(.opacity)
                case .back:
                    page("Welcome\nback.", "Your key came back from your iCloud Keychain. Your photos, friends and chats are on their way.")
                    {
                        VStack(alignment: .leading, spacing: 16) {
                            if let trouble {
                                Text(trouble).font(.fig(18)).foregroundStyle(Color.pencil)
                            } else {
                                ProgressView().controlSize(.large)
                            }
                        }
                    }.transition(.opacity)
                }
            }.frame(width: screen.size.width, height: screen.size.height).clipped().physical()
        } glass: {
            controls
        }
        .onAppear {
            step = start;
            if Camera.isTest {
                name = "Riya"; username = "riya"
            } else if close != nil {
                name = store.data.name == "You" ? "" : store.data.name; username = store.data.username ?? "";
                adult = store.data.adult == true
            }
        }
        .sheet(isPresented: $composing) {
            if let text {
                TextSheet(to: text.number, words: text.text) { sent in
                    composing = false; if sent { listen() }
                }.ignoresSafeArea()
            }
        }
        .task(id: username) { await look() }
        .task(id: step) {
            // While you wait in line, find out the moment you're let in.
            while step == .line, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15)); if (try? await online.refresh())?.inside == true { finish() }
            }
        }
    }
    private func go(_ s: Step) { focus = nil; trouble = nil; withAnimation(.easeInOut(duration: 0.55)) { step = s } }

    // MARK: Pages
    private func page<F: View>(_ title: String, _ sub: String, @ViewBuilder field: () -> F) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.fig(58)).tracking(-2.6).lineSpacing(-10)
            Text(sub).font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.top, 16).fixedSize(horizontal: false, vertical: true)
            field().padding(.top, 34)
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, screen.top + 74)
            .expose(0.1)
    }
    private var phone: some View {
        page(
            waiting ? "Listening\nfor it." : "One text\nfrom you.",
            waiting
                ? "This takes a few seconds. You can stay right here."
                : "Send us the text on the next screen. It proves your number is yours, so there's one account for each person. Nobody on Papped sees your number."
        ) {
            VStack(alignment: .leading, spacing: 18) {
                if waiting {
                    ProgressView().controlSize(.large)
                } else {
                    Text("Papped ••••••••").font(.pen(38)).padding(.horizontal, 20).padding(.vertical, 12).background(
                        Color.envelope,
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 5, topTrailingRadius: 22)
                    ).rotationEffect(.degrees(-1.5)).accessibilityHidden(true)
                    Text(
                        "Your carrier may charge for one text. Never send a Papped text because somebody else asked you to: it would sign them in as you."
                    ).font(.fig(15, .regular)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                    if !online.exists {
                        Text("Texting isn't switched on in this test version, so you can carry on without it.").font(.fig(17))
                            .foregroundStyle(Color.pencil).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
    private var pass: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your press pass.").font(.fig(46)).tracking(-1.9).padding(.bottom, 22)
            VStack(spacing: 0) {
                ZStack {
                    Color.flashRed
                    HStack {
                        Text("Papped").font(.fig(34, .semibold)).tracking(-1.8); Spacer(); Text("Press").font(.fig(17))
                    }.foregroundStyle(Color.card).padding(.horizontal, 18)
                    Capsule().fill(Color.paper).frame(width: 54, height: 9).offset(y: -24)
                }.frame(height: 74)
                VStack(alignment: .leading, spacing: 14) {
                    field("Name", "write it here", $name, .name)
                        .textInputAutocapitalization(.words).textContentType(.givenName).submitLabel(.next).onSubmit { focus = .username }
                        .onChange(of: name) { _, v in if v.count > 24 { name = String(v.prefix(24)) } }
                    field("Username", "how friends find you", $username, .username)
                        .textInputAutocapitalization(.never).keyboardType(.asciiCapable).submitLabel(.done)
                        .onChange(of: username) { _, v in
                            let c = Self.clean(v); if c != v { username = c }
                        }
                    Text(usernameNote).font(.fig(15, .regular)).foregroundStyle(free == false ? Color.pencil : Color.soft).frame(
                        minHeight: 20)
                }.padding(18)
            }.background(Color.card).clipShape(RoundedRectangle(cornerRadius: 10)).shadow(color: .ink.opacity(0.28), radius: 14, y: 9)
                .rotationEffect(.degrees(-1.2))
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { adult.toggle() }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5).stroke(Color.ink, lineWidth: 1.5); GreaseRing(on: adult, width: 4).padding(-5)
                    }.frame(width: 26, height: 26)
                    Text("I'm 18 or older").font(.fig(18)); Spacer()
                }.foregroundStyle(Color.ink).frame(minHeight: 52).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.top, 20).accessibilityAddTraits(adult ? .isSelected : [])
            if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil).padding(.top, 8) }
        }.foregroundStyle(Color.ink).padding(.horizontal, 24).padding(.top, screen.top + 58).expose(0.1)
    }
    private func field(_ t: String, _ hint: String, _ v: Binding<String>, _ f: Field) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t).font(.fig(14, .regular)).foregroundStyle(Color.soft)
            TextField("", text: v, prompt: Text(hint).foregroundStyle(Color.soft.opacity(0.75))).font(.pen(43)).autocorrectionDisabled()
                .focused($focus, equals: f).frame(height: 48).accessibilityLabel(t)
            Rectangle().fill(Color.ink.opacity(0.4)).frame(height: 1)
        }
    }
    private var queue: some View {
        page(
            "You're in\nthe line.",
            (online.me?.ahead ?? 0) > 0
                ? "\(online.me?.ahead ?? 0) people are ahead of you. We're letting one college in at a time, so your friends are here when you are."
                : "You're next. We're letting one college in at a time, so your friends are here when you are."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Got a code from your college?").font(.fig(20))
                field("Code", "type it here", $place, .place).textInputAutocapitalization(.characters)
                if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil) }
            }
        }
    }

    // MARK: Controls
    private var controls: some View {
        VStack(spacing: 10) {
            if [.phone, .name].contains(step), !waiting {
                HStack {
                    Button {
                        if step == .phone, let close { close() } else { go(step == .name ? .phone : .welcome) }
                    } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 26, minHeight: 28)
                    }.buttonStyle(.glass).accessibilityLabel("Back")
                    Spacer()
                }
            }
            Spacer()
            switch step {
            case .welcome:
                big("Join Papped") { begin() }
                quiet("Look around first") { done(true) }
            case .phone:
                if waiting {
                    quiet("It didn't send") { waiting = false }
                } else if online.exists {
                    big("Write the text") { ask() }
                } else {
                    big("Carry on") { go(.name) }
                }
            case .name: big("Next", !name.trimmed.isEmpty && username.count >= 3 && adult && free != false) { keep() }
            case .face: if !pictured, !FaceCheck.works || Camera.isTest || !online.exists { quiet("Do this later") { next() } }
            case .line: big("Use the code", !place.trimmed.isEmpty) { enter() }
            case .back: if trouble != nil { big("Try again") { restore() } }
            }
        }.padding(.horizontal, 22).padding(.top, 4).padding(.bottom, 8).expose(0.4)
    }
    private func big(_ t: String, _ ok: Bool = true, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            ZStack {
                Text(t).opacity(busy ? 0 : 1); if busy { ProgressView().tint(.paper) }
            }.font(.fig(18)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 42)
        }.buttonStyle(.glassProminent).tint(.ink).disabled(!ok || busy).opacity(ok ? 1 : 0.45)
    }
    private func quiet(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(t, action: act).font(.fig(16)).foregroundStyle(Color.soft).frame(minHeight: 40)
    }

    // MARK: What happens
    private func work(_ f: @escaping () async throws -> Void) {
        guard !busy else { return }; busy = true; trouble = nil; focus = nil
        Task { @MainActor in
            do { try await f() } catch { withAnimation { trouble = Trouble.words(error) } }; busy = false
        }
    }
    /// If this is a new iPhone and your key came with you, you're already signed up.
    private func begin() {
        guard online.exists, store.findKey() else { go(.phone); return }
        work {
            do { guard try await online.refresh().phone else { go(.phone); return } } catch { go(.phone); throw error }
            go(.back); busy = false; restore()
        }
    }
    private func restore() { work { if try await online.bringBack() { done(false) } else { go(.name) } } }
    private func ask() {
        work {
            text = try await online.askForText()
            if MFMessageComposeViewController.canSendText() {
                composing = true
            } else {
                trouble = "This iPhone can't send texts right now. Check that it has a SIM and signal."
            }
        }
    }
    private func listen() {
        withAnimation { waiting = true }
        Task { @MainActor in
            let ok = (try? await online.waitForText()) == true; guard waiting else { return }; waiting = false
            if ok { go(.name) } else { trouble = "We didn't get it. If your phone is out of balance or signal, fix that and try again." }
        }
    }
    static func clean(_ v: String) -> String {
        String(v.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_") }.prefix(20))
    }
    private var usernameNote: String {
        free == false
            ? "Somebody has that one."
            : username.isEmpty
                ? "Letters, numbers, dots and underscores."
                : username.count < 3 ? "At least three letters." : free == true ? "It's yours." : " "
    }
    private func look() async {
        free = nil; guard step == .name, online.exists, username.count >= 3, username != store.data.username else { return }
        try? await Task.sleep(for: .milliseconds(350)); if Task.isCancelled { return }
        let f = try? await online.isFree(username); if !Task.isCancelled { free = f }
    }
    private func keep() {
        work {
            if online.exists { try await online.save(name: name.trimmed, username: username) } else { store.data.username = username }
            store.data.name = name.trimmed; store.data.adult = true; if store.data.joined { store.announce() }
            if store.data.portrait != nil { try? await online.sendPortrait(); next() } else { go(.face) }
        }
    }
    private func next() { if online.exists, online.me?.inside == false { go(.line) } else { finish() } }
    private func enter() {
        work {
            try await online.save(place: place.trimmed); finish()
        }
    }
    private func finish() { done(false) }
}

/// Apple's own message sheet, with the text already written. Papped can't send it for you, or read anything else.
private struct TextSheet: UIViewControllerRepresentable {
    let to: String, words: String
    var done: (Bool) -> Void
    final class Ear: NSObject, MFMessageComposeViewControllerDelegate {
        var done: (Bool) -> Void
        init(_ d: @escaping (Bool) -> Void) { done = d }
        func messageComposeViewController(_ c: MFMessageComposeViewController, didFinishWith r: MessageComposeResult) { done(r == .sent) }
    }
    func makeCoordinator() -> Ear { Ear(done) }
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let c = MFMessageComposeViewController(); c.recipients = [to]; c.body = words; c.messageComposeDelegate = context.coordinator;
        return c
    }
    func updateUIViewController(_ c: MFMessageComposeViewController, context: Context) {}
}

/// You're famous to twelve people.
struct Welcome: View {
    @Environment(\.screen) private var screen
    var body: some View {
        ZStack(alignment: .top) {
            Wheel().padding(.top, screen.top + 14)
            VStack(spacing: 0) {
                Text("Papped").font(.fig(22, .semibold)).tracking(-0.8).foregroundStyle(Color.flashRed).padding(.bottom, 4)
                Text("You're famous to\ntwelve people.").font(.fig(42)).tracking(-1.5).lineSpacing(-6).fixedSize(
                    horizontal: false, vertical: true)
                Text("Real people. Real photos.\nNobody pretending.").font(.fig(18, .regular)).foregroundStyle(Color.soft)
                    .padding(.top, 9)
            }.multilineTextAlignment(.center).foregroundStyle(Color.ink).frame(maxWidth: .infinity).padding(
                .top, screen.size.height * 0.505
            ).expose(0.35)
        }
    }
}
/// Three prints, always three, and always moving: each one drifts in from the right, stops being shy for a moment, and leaves to the left.
/// Eighteen of them go round for ever. Drag it and it goes with you.
struct Wheel: View {
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.scenePhase) private var phase
    static let photos: [(String, String)] = [
        ("saree", "caught by Meera"), ("shore", "caught by Zoya"), ("noodles", "third bowl"), ("redcup", "caught by Kabir"),
        ("street", "lost on purpose"), ("hiding", "no comment"),
        ("stage", "worth the queue"), ("tea", "4 in the morning"), ("trees", "caught by Aisha"), ("pizza", "he had one slice"),
        ("market", "Sunday"), ("seaside", "caught by Tara"),
        ("petals", "off the floor"), ("drinks", "it was one drink"), ("hills", "caught by Meera"), ("keys", "in the fridge"),
        ("crowd", "somewhere in here"), ("redhands", "last song"),
    ]
    private static let each = 2.6
    @State private var start = Date.now
    @State private var turned = 0.0
    @State private var held: Double?
    @State private var strobe = 0.0
    @State private var out = 0.0
    var body: some View {
        TimelineView(.animation(paused: calm || phase != .active)) { c in
            let t = place(c.date), n = Int(t.rounded(.down))
            ZStack {
                ForEach((n - 2)...(n + 3), id: \.self) { i in
                    let d = Double(i) - t, a = abs(d)
                    if a < 2.3 {
                        let p = Self.photos[((i % Self.photos.count) + Self.photos.count) % Self.photos.count]
                        Card(photo: p.0, words: p.1, width: screen.size.width * 0.58).equatable().overlay {
                            Color.white.opacity(i == 0 ? strobe : 0)
                        }
                        .modifier(Spot(d: d, w: screen.size.width, out: out)).zIndex(10 - a)
                    }
                }
            }
        }.frame(width: screen.size.width).contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 8).onChanged { g in
                if held == nil { held = turned; Feel.warm() }; let was = place(.now).rounded();
                turned = (held ?? 0) - g.translation.width / (screen.size.width * 0.42)
                if place(.now).rounded() != was { Feel.play(.tick) }
            }.onEnded { g in
                // Let go and it keeps going the way you threw it.
                let more = -(g.predictedEndTranslation.width - g.translation.width) / (screen.size.width * 0.42); held = nil
                withAnimation(.spring(duration: 0.8, bounce: 0.1)) { turned += max(-3, min(3, more)) }
            }
        ).accessibilityElement().accessibilityLabel("Photos of friends, taken by friends")
            .task {
                start = .now.addingTimeInterval(1.6); withAnimation(.timingCurve(0.16, 0.7, 0.1, 1, duration: 1.5).delay(0.25)) { out = 1 }
                guard !calm else { return }; try? await Task.sleep(for: .seconds(1.4)); strobe = 0.95; Feel.play(.focus)
                withAnimation(.easeOut(duration: 1)) { strobe = 0 }
            }
    }
    /// Which photo is in the middle, and how far along. It never stops, but it lingers on each.
    private func place(_ now: Date) -> Double {
        let x = calm ? 0 : max(0, now.timeIntervalSince(start)) / Self.each, f = x - x.rounded(.down)
        return x.rounded(.down) + f - sin(2 * .pi * f) / (2 * .pi) * 0.82 + turned
    }
    /// The left, middle and right places, and everything in between.
    private struct Spot: ViewModifier, Animatable {
        var d: Double; let w: CGFloat; var out: Double
        var animatableData: Double {
            get { out }
            set { out = newValue }
        }
        func body(content: Content) -> some View {
            let stops: [(x: Double, y: Double, turn: Double, size: Double)] = [
                (-0.98, 64, -19, 0.78), (-0.33, 20, -9, 0.828), (0, 0, -2, 1), (0.34, 6, 10, 0.828), (0.99, 52, 20, 0.78),
            ]
            let k = max(0, min(3.999, d + 2)), i = Int(k), f = k - Double(i), a = stops[i], b = stops[i + 1]
            func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * f }
            return content.scaleEffect(mix(a.size, b.size)).rotationEffect(.degrees(-2 + (mix(a.turn, b.turn) + 2) * out)).offset(
                x: w * mix(a.x, b.x) * out, y: mix(a.y, b.y))
        }
    }
    private struct Card: View, Equatable {
        let photo: String, words: String, width: CGFloat
        var body: some View {
            PrintCard(print: Print(id: photo, asset: photo, caption: words, focus: .init(x: 0.5, y: 0.25)), height: width * 1.2).frame(
                width: width)
        }
    }
}
