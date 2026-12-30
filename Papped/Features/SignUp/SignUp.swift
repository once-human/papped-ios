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
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var strobe = 0.0
    @State private var out = false
    var body: some View {
        let w = screen.size.width
        ZStack(alignment: .top) {
            ZStack {
                card("redhands", "", w * 0.48).rotationEffect(.degrees(out ? -9 : -2)).offset(x: out ? -w * 0.33 : 0, y: 26)
                card("shore", "", w * 0.48).rotationEffect(.degrees(out ? 10 : 2)).offset(x: out ? w * 0.34 : 0, y: 12)
                card("saree", "caught by Meera", w * 0.58).overlay { Color.white.opacity(strobe) }.rotationEffect(.degrees(-2))
            }.frame(width: w).padding(.top, screen.top + 14)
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
        .task {
            withAnimation(.timingCurve(0.16, 0.7, 0.1, 1, duration: 1.5).delay(0.25)) { out = true }
            guard !calm else { return }; try? await Task.sleep(for: .seconds(1.5)); strobe = 0.95;
            withAnimation(.easeOut(duration: 1)) { strobe = 0 }
        }
    }
    private func card(_ a: String, _ t: String, _ w: CGFloat) -> some View {
        PrintCard(print: Print(id: a, asset: a, caption: t, focus: .init(x: 0.5, y: 0.25)), height: w * 1.2).frame(width: w)
    }
}
