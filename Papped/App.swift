import SwiftUI

@main struct PappedApp: App {
    @State private var store = Store()
    var body: some Scene { WindowGroup { Root().environment(store).preferredColorScheme(.light) } }
}

struct Root: View {
    enum Over: Equatable { case darkroom([Shot]), sheet, thread, file, people, person(Person), photo(Print), caught(String) }
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @StateObject private var camera = Camera()
    @StateObject private var nearby = Nearby()
    @State private var stack: [Over] = []
    @State private var issue = false
    @State private var drag: CGFloat = 0
    private let peek: CGFloat = 86

    var body: some View {
        GeometryReader { g in
            let safe = g.safeAreaInsets, full = CGSize(width: g.size.width, height: g.size.height + safe.top + safe.bottom)
            ZStack {
                if !store.data.joined {
                    Join(top: safe.top, size: full) { n in withAnimation(.easeInOut(duration: 0.8)) { store.data.name = n; store.data.joined = true } }.transition(.opacity)
                } else {
                    CameraScreen(camera: camera, top: safe.top, develop: { s in push(.darkroom(s)) })
                    folded(full, safe.top)
                }
                ForEach(Array(stack.enumerated()), id: \.offset) { _, o in over(o, full, safe.top).transition(.opacity) }
            }.frame(width: full.width, height: full.height).ignoresSafeArea()
        }
        .ignoresSafeArea(.keyboard)
        .background(Color.film.ignoresSafeArea()).statusBarHidden()
        .onAppear {
            #if DEBUG
            openForTest()
            #endif
            let s = store
            nearby.me = { (s.data.me ?? "", s.data.name) }; nearby.isFriend = s.isFriend; nearby.befriend = { i, n in withAnimation(.settle) { s.befriend(i, n) } }
            nearby.received = { d, i in withAnimation(.settle) { s.receive(d, from: i) } }; nearby.outbox = s.jpegs; nearby.delivered = s.delivered
        }
        .onChange(of: wantsNearby, initial: true) { _, on in on ? nearby.start() : nearby.stop() }
        .onChange(of: store.data.outbox) { _, _ in nearby.flush() }
        .alert("\(nearby.ask?.name ?? "Someone") wants to be friends", isPresented: Binding(get: { nearby.ask != nil }, set: { _ in }), presenting: nearby.ask) { a in
            Button("Add them") { a.answer(true) }; Button("Not now", role: .cancel) { a.answer(false) }
        } message: { _ in Text("You'll be able to send each other photos when you're together.") }
        .onChange(of: wantsCamera, initial: true) { _, on in on ? camera.start() : camera.stop() }
    }
    /// Looks for people once you've opened People, or once you have friends to find.
    private var wantsNearby: Bool { phase == .active && store.data.joined && !Camera.isTest && (stack.contains(.people) || !store.friends.isEmpty) }
    private var wantsCamera: Bool {
        guard phase == .active else { return false }
        if case .caught = stack.last { return true }
        return store.data.joined && stack.isEmpty && !issue
    }
    #if DEBUG
    /// Opens one screen directly, with stand-in photos, so it can be checked on a real phone.
    private func openForTest() {
        guard Camera.isTest, let go = Camera.testScreen else { return }
        store.data.name = "Riya"; store.data.joined = true; store.data.crew = ["Kabir", "Meera", "Aisha"]
        for (i, a) in ["meera", "kabir", "hands", "walk"].enumerated() { if let u = UIImage(named: a), let p = Camera.print(u, mono: i == 2) { _ = store.add(p, who: ["Meera", "Kabir", "Aisha", "Kabir"][i], by: "Riya", ofMe: false) } }
        func me(_ a: String, _ by: String) -> Shot? { UIImage(named: a).flatMap { store.add($0, who: "Riya", by: by, ofMe: true) } }
        let roll = store.roll
        if go != "roll" && go != "rolllit" { store.set(Set(roll.prefix(3).map(\.id)), .printed) }
        if !["one", "onelit", "tally", "youempty"].contains(go), let a = me("riyaflash", "Meera"), let b = me("riyasun", "Kabir") { store.set([a.id, b.id], .printed) }
        switch go {
        case "roll", "rolllit": stack = [.darkroom(roll)]
        case "one", "onelit", "tally": if let s = me("riyasun", "Kabir") { stack = [.darkroom([s])] }
        case "you", "youempty": stack = [.file]
        case "people": store.befriend("x", "Tara"); stack = [.people]
        case "person": stack = [.person(Sample.people[0])]
        case "photo": if let s = store.printed.first { stack = [.photo(store.print(s))] }
        case "sheet": stack = [.sheet]
        case "thread": stack = [.thread]
        case "camera": break
        default: issue = true
        }
    }
    #endif
    private func push(_ o: Over) { withAnimation(.easeInOut(duration: 0.55)) { stack.append(o) } }
    private func pop() { withAnimation(.easeInOut(duration: 0.5)) { _ = stack.popLast() } }

    /// The magazine lives folded under the camera. It's one object, and you pull it.
    private func folded(_ s: CGSize, _ top: CGFloat) -> some View {
        let shut = s.height - peek, y = min(shut, max(0, (issue ? 0 : shut) + drag))
        return IssueScreen(size: s, top: top, open: 1 - y / shut, close: { withAnimation(.settle) { issue = false; drag = 0 } }, show: { push(.photo($0)) }, goSheet: { push(.sheet) }, goThread: { push(.thread) }, goFile: { push(.file) }, goPeople: { push(.people) }, openPerson: { push(.person($0)) }, develop: { push(.darkroom([$0])) })
            .frame(width: s.width, height: s.height).clipped().shadow(color: .black.opacity(0.5), radius: 16, y: -4)
            .overlay {
                if !issue {
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(coordinateSpace: .global).onChanged { drag = $0.translation.height }.onEnded { v in
                            withAnimation(.settle) { issue = v.predictedEndTranslation.height < -160; drag = 0 }
                        })
                        .onTapGesture { withAnimation(.settle) { issue = true } }
                        .accessibilityLabel("Issue 14 is out. Open it").accessibilityAddTraits(.isButton)
                }
            }
            .offset(y: y).sensoryFeedback(.impact(weight: .light), trigger: issue)
    }

    @ViewBuilder private func over(_ o: Over, _ s: CGSize, _ top: CGFloat) -> some View {
        switch o {
        case .caught(let by):
            CameraScreen(camera: camera, top: top, catcher: by, develop: { shots in withAnimation(.easeInOut(duration: 0.7)) { stack[stack.count - 1] = .darkroom(shots) } }, cancel: pop)
        case .darkroom(let shots):
            Darkroom(shots: shots, top: top, finish: {
                withAnimation(.easeInOut(duration: 0.7)) { _ = stack.popLast() }
            }, toIssue: { withAnimation(.easeInOut(duration: 0.7)) { stack = []; issue = true } })
        case .people: PeopleScreen(nearby: nearby, size: s, top: top, back: pop, open: { push(.person($0)) })
        case .person(let p): PersonScreen(person: p, size: s, top: top, back: pop, show: { push(.photo($0)) })
        case .sheet: DinnerSheet(width: s.width, top: top, back: pop) { push(.photo($0)) }
        case .thread: Thread(back: pop, top: top)
        case .photo(let p): PhotoScreen(print: p, size: s, top: top, back: pop)
        case .file: FileScreen(size: s, top: top, back: pop, show: { push(.photo($0)) }, getCaught: { push(.caught($0)) }, reset: { withAnimation(.easeInOut(duration: 0.6)) { stack = []; issue = false; store.startOver() } })
        }
    }
}

/// Type your name and it becomes the masthead. That's the whole sign-up.
struct Join: View {
    let top: CGFloat
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var calm
    var done: (String) -> Void
    @State private var name = ""
    @State private var strobe = 0.0
    @FocusState private var typing: Bool

    var body: some View {
        Page {
            ZStack(alignment: .topLeading) {
                Photo(print: Print(id: "h", asset: "riyaflash", caption: "", back: "", by: "", focus: .init(x: 0.5, y: 0.2))).overlay { Color.white.opacity(strobe) }
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.62), location: 0.55), .init(color: .black.opacity(0.88), location: 0.8)], startPoint: .top, endPoint: .bottom)
                Text(name.trimmed.isEmpty ? "Papped" : name).font(.fig(112, .semibold)).tracking(-7).lineLimit(1).minimumScaleFactor(0.3).foregroundStyle(Color.flashRed).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: name).frame(maxWidth: .infinity).frame(height: 108).padding(.horizontal, 18).padding(.top, top + 8)
            }.frame(width: size.width, height: size.height).clipped()
        } glass: {
            VStack(alignment: .leading, spacing: 0) {
                if !typing { Spacer() } else { Color.clear.frame(height: top + 210) }
                Text("Everyone gets a magazine.").font(.fig(typing ? 30 : 47)).tracking(-1.5).lineSpacing(-6)
                if !typing { Text("Put your name on yours. Your friends do the rest.").font(.fig(18)).padding(.top, 12) }
                TextField("", text: $name, prompt: Text("Your name").foregroundStyle(.white.opacity(0.75))).font(.fig(21)).focused($typing).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done).onSubmit { go() }.padding(.horizontal, 22).frame(height: 58).glassEffect(.regular.interactive(), in: .capsule).padding(.top, 24).accessibilityLabel("Your name")
                HStack(spacing: 12) {
                    Button { done("You") } label: { Text("Skip").font(.fig(18)).padding(.horizontal, 14).frame(minHeight: 46) }.buttonStyle(.glass)
                    Button(action: go) { Text("That's me").font(.fig(18)).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.glassProminent).tint(.flashRed).disabled(name.trimmed.isEmpty)
                }.padding(.top, 12)
                if typing { Spacer() }
            }.foregroundStyle(.white).padding(.horizontal, 22).padding(.bottom, typing ? 0 : 46).environment(\.colorScheme, .dark).animation(.settle, value: typing)
        }
        .task { guard !calm else { return }; try? await Task.sleep(for: .seconds(1.1)); strobe = 0.95; withAnimation(.easeOut(duration: 1)) { strobe = 0 } }
    }
    private func go() { let n = name.trimmed; if !n.isEmpty { typing = false; done(n) } }
}
extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
