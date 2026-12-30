import SwiftUI

enum Accounts { static let codeLength = 6 }

struct Dial: Hashable, Identifiable {
    let name: String, code: String, digits: ClosedRange<Int>
    var id: String { name }
    static let all = [
        Dial(name: "India", code: "+91", digits: 10...10), Dial(name: "United States", code: "+1", digits: 10...10),
        Dial(name: "United Kingdom", code: "+44", digits: 10...10),
        Dial(name: "United Arab Emirates", code: "+971", digits: 9...9), Dial(name: "Singapore", code: "+65", digits: 8...8),
        Dial(name: "Australia", code: "+61", digits: 9...9), Dial(name: "Germany", code: "+49", digits: 7...11),
    ]
}

/// Welcome, number, code, press pass. Every step can be left, and looking around needs none of them.
struct SignUp: View {
    enum Step { case welcome, phone, code, pass }
    @Environment(Store.self) private var store
    @Environment(Server.self) private var server
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    var start = Step.welcome
    /// The name they gave, and whether they said they're an adult.
    var done: (String, Bool) -> Void
    @State private var step = Step.welcome
    @State private var dial = Dial.all[0]
    @State private var number = ""
    @State private var code = ""
    @State private var name = ""
    @State private var adult = false
    @State private var stamped = false
    @State private var soon: String?
    /// In test mode the server hands the code back instead of texting it.
    @State private var shown: String?
    @State private var working = false
    @State private var wrong: String?
    @State private var lost = false
    private var phone: String { dial.code + number }
    @FocusState private var focus: Step?

    var body: some View {
        Page {
            ZStack(alignment: .top) {
                Color.paper
                switch step {
                case .welcome: Welcome().transition(.opacity)
                case .phone:
                    page("What's your\nnumber?", "One number, one person. That's how we keep the bots out.") { phoneField }.transition(
                        .opacity)
                case .code:
                    page(
                        "Read us\nthe code.",
                        shown.map { "Texts aren't switched on yet, so here it is: \($0)" } ?? "Sent to \(dial.code) \(number)."
                    ) { codeField }.transition(.opacity)
                case .pass: pass.transition(.opacity)
                }
            }.frame(width: screen.size.width, height: screen.size.height).clipped().physical()
        } glass: {
            controls
        }
        .onAppear { step = start }
        .onChange(of: step) { _, s in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450)); focus = s == .welcome ? nil : s
            }
        }
        .alert("\(soon ?? "") sign-in isn't switched on yet", isPresented: Binding(get: { soon != nil }, set: { if !$0 { soon = nil } })) {
            Button("Carry on with my name") { go(.pass) }; Button("Back", role: .cancel) {}
        } message: {
            Text("Use your number, or make your press pass now and sign in later.")
        }
        .alert("That didn't work", isPresented: Binding(get: { wrong != nil }, set: { if !$0 { wrong = nil } })) {
            if lost { Button("Carry on without signing in") { go(.pass) } }
            Button("OK", role: .cancel) {}
        } message: {
            Text(wrong ?? "")
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: stamped)
    }
    private func send() {
        working = true; code = ""
        Task {
            defer { working = false }
            do { shown = try await server.start(phone); lost = false; if step != .code { go(.code) } } catch {
                lost = !server.reachable; wrong = error.localizedDescription
            }
        }
    }
    private func check() {
        guard !working else { return }
        working = true
        Task {
            defer { working = false }
            do {
                let me = try await server.verify(phone, code); store.data.me = me.id
                if me.known, me.name != "Someone" { name = me.name }
                go(.pass)
            } catch { code = ""; lost = !server.reachable; wrong = error.localizedDescription }
        }
    }
    private func go(_ s: Step) { focus = nil; withAnimation(.easeInOut(duration: 0.55)) { step = s } }

    // MARK: Pages
    private func page<F: View>(_ title: String, _ sub: String, @ViewBuilder field: () -> F) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.fig(58)).tracking(-2.6).lineSpacing(-8)
            Text(sub).font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.top, 14).fixedSize(horizontal: false, vertical: true)
            field().padding(.top, 34)
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, screen.top + 74)
            .expose(0.1)
    }
    private var phoneField: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                Menu {
                    ForEach(Dial.all) { d in Button("\(d.name) \(d.code)") { dial = d } }
                } label: {
                    HStack(spacing: 5) {
                        Text(dial.code); Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold))
                    }.font(.fig(27)).foregroundStyle(Color.ink).frame(minHeight: 54)
                }.accessibilityLabel("Country, \(dial.name)")
                TextField("", text: $number, prompt: Text("98200 00000").foregroundStyle(Color.soft.opacity(0.7))).font(.fig(27))
                    .monospacedDigit().keyboardType(.phonePad).textContentType(.telephoneNumber).focused($focus, equals: .phone).frame(
                        minHeight: 54
                    ).accessibilityLabel("Phone number")
                    .onChange(of: number) { _, v in number = String(v.filter(\.isNumber).prefix(dial.digits.upperBound)) }
            }
            Rectangle().fill(Color.ink).frame(height: 1.5)
        }
    }
    private var codeField: some View {
        ZStack {
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($focus, equals: .code)
                .foregroundStyle(.clear).tint(.clear).frame(height: 70).accessibilityLabel("Six digit code")
                .onChange(of: code) { _, v in
                    code = String(v.filter(\.isNumber).prefix(Accounts.codeLength)); if code.count == Accounts.codeLength { check() }
                }
            HStack(spacing: 10) {
                ForEach(0..<Accounts.codeLength, id: \.self) { i in
                    let d = i < code.count ? String(Array(code)[i]) : ""
                    Text(d).font(.pen(50)).frame(maxWidth: .infinity).frame(height: 66).background(Color.card).overlay(alignment: .bottom) {
                        Rectangle().fill(i == code.count ? Color.flashRed : Color.ink.opacity(0.5)).frame(height: 2)
                    }
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    /// A press pass, because everyone here is the photographer. The photo is missing on purpose.
    private var pass: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your press pass.").font(.fig(46)).tracking(-1.9).padding(.bottom, 22)
            VStack(spacing: 0) {
                ZStack {
                    Color.flashRed;
                    HStack {
                        Text("Papped").font(.fig(34, .semibold)).tracking(-1.8); Spacer(); Text("Press").font(.fig(17))
                    }.foregroundStyle(Color.card).padding(.horizontal, 18);
                    Capsule().fill(Color.paper).frame(width: 54, height: 9).offset(y: -24)
                }.frame(height: 74)
                HStack(alignment: .top, spacing: 16) {
                    ZStack {
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.15, blue: 0.09), Color(red: 0.13, green: 0.08, blue: 0.05)],
                            startPoint: .topLeading, endPoint: .bottomTrailing);
                        Text("someone else\ntakes this").font(.pen(23)).multilineTextAlignment(.center).foregroundStyle(Color.envelope)
                    }.frame(width: 104, height: 130)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Name").font(.fig(14, .regular)).foregroundStyle(Color.soft)
                        TextField("", text: $name, prompt: Text("write it here").foregroundStyle(Color.soft.opacity(0.75))).font(.pen(43))
                            .textInputAutocapitalization(.words).autocorrectionDisabled().textContentType(.givenName).submitLabel(.done)
                            .focused($focus, equals: .pass).frame(height: 50)
                            .onChange(of: name) { _, v in if v.count > 24 { name = String(v.prefix(24)) } }
                        Rectangle().fill(Color.ink.opacity(0.4)).frame(height: 1)
                        Text("May photograph friends.\nMay not photograph self.").font(.fig(14, .regular)).foregroundStyle(Color.soft)
                            .padding(.top, 12)
                    }
                }.padding(18)
            }.background(Color.card).clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .bottomTrailing) {
                    Text("Let them in").font(.fig(23, .semibold)).foregroundStyle(Color.flashRed).padding(.horizontal, 12).padding(
                        .vertical, 5
                    ).overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.flashRed, lineWidth: 3)).rotationEffect(.degrees(-9)).opacity(
                        stamped ? 0.88 : 0
                    ).scaleEffect(stamped ? 1 : 1.18).padding(14)
                }
                .shadow(color: .ink.opacity(0.28), radius: 14, y: 9).rotationEffect(.degrees(-1.2))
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
        }.foregroundStyle(Color.ink).padding(.horizontal, 24).padding(.top, screen.top + 58).expose(0.1)
    }

    // MARK: Controls
    private var controls: some View {
        VStack(spacing: 10) {
            if step != .welcome {
                HStack {
                    Button {
                        go(step == .code ? .phone : .welcome)
                    } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 26, minHeight: 28)
                    }.buttonStyle(.glass).accessibilityLabel("Back"); Spacer()
                }
            }
            Spacer()
            switch step {
            case .welcome:
                Button {
                    go(.phone)
                } label: {
                    wide("Continue with your number")
                }.buttonStyle(.glassProminent).tint(.ink)
                HStack(spacing: 10) {
                    Button {
                        soon = "Apple"
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "apple.logo"); Text("Apple")
                        }.font(.fig(17)).frame(maxWidth: .infinity, minHeight: 38)
                    }.accessibilityLabel("Continue with Apple")
                    Button {
                        soon = "Google"
                    } label: {
                        Text("Google").font(.fig(17)).frame(maxWidth: .infinity, minHeight: 38)
                    }.accessibilityLabel("Continue with Google")
                }.buttonStyle(.glass).tint(.ink)
                Button("Look around first") { done("You", false) }.font(.fig(16)).foregroundStyle(Color.soft).frame(minHeight: 40)
            case .phone:
                next(working ? "One moment" : "Send the code", dial.digits.contains(number.count) && !working) { send() }
            case .code:
                Button("Send a new code") { send() }.font(.fig(16)).foregroundStyle(Color.soft).frame(minHeight: 44).disabled(working)
            case .pass: next("Let me in", !name.trimmed.isEmpty && adult) { enter() }
            }
        }.padding(.horizontal, 22).padding(.top, 4).padding(.bottom, 8).expose(0.4)
    }
    private func wide(_ t: String) -> some View {
        Text(t).font(.fig(18)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 42)
    }
    private func next(_ t: String, _ ok: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { wide(t) }.buttonStyle(.glassProminent).tint(.ink).disabled(!ok || stamped).opacity(ok ? 1 : 0.45)
    }
    private func enter() {
        focus = nil
        withAnimation(calm ? nil : .timingCurve(0.3, 0, 0.1, 1, duration: 0.32)) { stamped = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1100)); done(name.trimmed, true)
        }
    }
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
                card("saree", "no photos please", w * 0.58).overlay { Color.white.opacity(strobe) }.rotationEffect(.degrees(-2))
            }.frame(width: w).padding(.top, screen.top + 14)
            VStack(spacing: 0) {
                Text("Papped").font(.fig(22, .semibold)).tracking(-0.8).foregroundStyle(Color.flashRed).padding(.bottom, 4)
                Text("You're famous to\ntwelve people.").font(.fig(42)).tracking(-1.5).lineSpacing(-6).fixedSize(
                    horizontal: false, vertical: true)
                Text("A weekly magazine of you and\nyour friends, shot by each other.").font(.fig(18, .regular)).foregroundStyle(Color.soft)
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
