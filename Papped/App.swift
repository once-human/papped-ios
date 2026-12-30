import SwiftUI

@main struct PappedApp: App {
    @State private var store = Store()
    @State private var router = Router()
    var body: some Scene { WindowGroup { Root().environment(store).environment(router).preferredColorScheme(.light) } }
}

enum Route: Hashable { case read(UUID), photo(Print), sheet(String, [Pic]), friend(String), thread, settings, story(UUID) }

@Observable final class Router {
    enum Tab: Hashable { case issue, people, make, you, camera }
    enum Capture: Equatable { case camera(String?), darkroom([Shot]) }
    var tab = Tab.issue
    var paths: [Tab: [Route]] = [:]
    var capture: Capture?
    var out: Issue?
    func go(_ r: Route) { paths[tab, default: []].append(r) }
    func back() { _ = paths[tab]?.popLast() }
    func open(_ c: Capture?) { withAnimation(.easeInOut(duration: 0.65)) { capture = c } }
    func home(_ t: Tab) { paths[t] = []; tab = t }
}

struct Root: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    @StateObject private var camera = Camera()
    @StateObject private var nearby = Nearby()
    @State private var screen = Screen()
    @State private var step = 0

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            // Measured on its own, so nothing on screen can change the measurement.
            Color.clear.onGeometryChange(for: Screen.self) { g in Screen(size: CGSize(width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom), top: g.safeAreaInsets.top, bottom: g.safeAreaInsets.bottom) } action: { if $0.bottom < 120 { screen = $0 } }
            if store.data.joined { tabs.transition(.opacity) }
            else { Join { n in withAnimation(.easeInOut(duration: 0.8)) { store.data.name = n; store.data.joined = true; store.seed() } }.transition(.opacity) }
            if let c = router.capture { capture(c).transition(.opacity).zIndex(2) }
            if let i = router.out { Out(issue: i).transition(.opacity).zIndex(3) }
        }.id(step)
        .environment(\.screen, screen).statusBarHidden()
        .onAppear {
            #if DEBUG
            openForTest()
            if ProcessInfo.processInfo.arguments.contains("-tour") { tour() }
            #endif
            let s = store
            nearby.me = { (s.data.me ?? "", s.data.name) }; nearby.isFriend = s.isFriend; nearby.befriend = { i, n in withAnimation(.settle) { s.befriend(i, n) } }
            nearby.received = { n, i in withAnimation(.settle) { s.receive(n, from: i) } }; nearby.delivered = s.delivered
            nearby.outbox = { s.waitingFor($0).map(\.id.uuidString) }
            nearby.write = { f, l in s.waitingFor(f).first { $0.id.uuidString == l }.flatMap(s.note(for:)) }
        }
        .onChange(of: wantsNearby, initial: true) { _, on in on ? nearby.start() : nearby.stop() }
        .onChange(of: store.data.mail) { _, _ in nearby.flush() }
        .alert("\(nearby.ask?.name ?? "Someone") wants to be friends", isPresented: Binding(get: { nearby.ask != nil }, set: { _ in }), presenting: nearby.ask) { a in
            Button("Add them") { a.answer(true) }; Button("Not now", role: .cancel) { a.answer(false) }
        } message: { _ in Text("You'll get each other's issues and photos whenever you're together.") }
        .onChange(of: wantsCamera, initial: true) { _, on in on ? camera.start() : camera.stop() }
    }
    /// Looks for people once you've opened People, or once you have friends to find.
    private var wantsNearby: Bool { phase == .active && store.data.joined && !Camera.isTest && (router.tab == .people || !store.friends.isEmpty) }
    private var wantsCamera: Bool { if phase == .active, case .camera = router.capture { return true }; return false }

    private var tabs: some View {
        TabView(selection: Binding(get: { router.tab }, set: { t in
            if t == .camera { router.open(.camera(nil)) } else if t == router.tab { router.paths[t] = [] } else { router.tab = t }
        })) {
            Tab("Home", systemImage: "house", value: Router.Tab.issue) { Stack(tab: .issue, nearby: nearby) { HomeScreen() } }
            Tab("People", systemImage: "person.2", value: Router.Tab.people) { Stack(tab: .people, nearby: nearby) { PeopleScreen(nearby: nearby) } }
            Tab("Create", systemImage: "square.and.pencil", value: Router.Tab.make) { Stack(tab: .make, nearby: nearby) { MakeScreen() } }
            Tab("You", systemImage: "person.crop.circle", value: Router.Tab.you) { Stack(tab: .you, nearby: nearby) { YouScreen() } }
                .badge(store.waiting.count)
            Tab("Camera", systemImage: "camera.fill", value: Router.Tab.camera, role: .search) { Color.film.ignoresSafeArea() }
        }
        .tint(.flashRed).tabBarMinimizeBehavior(.onScrollDown)
    }

    @ViewBuilder private func capture(_ c: Router.Capture) -> some View {
        switch c {
        case .camera(let by): CameraScreen(camera: camera, catcher: by, develop: { router.open(.darkroom($0)) }, cancel: { router.open(nil) })
        case .darkroom(let shots): Darkroom(shots: shots, finish: { router.open(nil) }, toIssue: { router.home(.make); router.open(nil) })
        }
    }
    #if DEBUG
    /// Walks through its own screens and saves a picture of each, of this app only.
    private func tour() {
        let a = ProcessInfo.processInfo.arguments, list = a[(a.firstIndex(of: "-tour")! + 1)...].first?.split(separator: ",").map(String.init) ?? []
        let dir = URL.documentsDirectory.appending(path: "tour"); try? FileManager.default.removeItem(at: dir); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Task { @MainActor in
            for (n, g) in list.enumerated() {
                store.startOver(); router.paths = [:]; router.tab = .issue; router.capture = nil; router.out = nil
                Camera.testScreen = g; openForTest(); step = n + 1
                try? await Task.sleep(for: .milliseconds(g == "published" ? 3600 : 2600))
                guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { continue }
                let f = UIGraphicsImageRendererFormat(); f.scale = 1.5
                let i = UIGraphicsImageRenderer(bounds: w.bounds, format: f).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }
                try? i.jpegData(compressionQuality: 0.85)?.write(to: dir.appending(path: g + ".jpg"))
                w.rootViewController?.presentedViewController?.dismiss(animated: false)
            }
            if let i = store.stand.first, let u = Press.pdf(i, store: store, screen: screen) { try? FileManager.default.copyItem(at: u, to: dir.appending(path: "issue.pdf")) }
            try? Data().write(to: dir.appending(path: "done"))
        }
    }
    /// Opens one screen directly, with stand-in photos, so it can be checked on a real phone.
    private func openForTest() {
        guard Camera.isTest, let go = Camera.testScreen else { return }
        store.data.name = "Riya"; store.data.joined = true; store.data.crew = ["Kabir", "Meera", "Aisha"]
        for (i, a) in ["meera", "kabir", "hands", "walk"].enumerated() { if let u = UIImage(named: a), let p = Camera.print(u, mono: i == 2) { _ = store.add(p, who: ["Meera", "Kabir", "Aisha", "Kabir"][i], by: "Riya", ofMe: false) } }
        func me(_ a: String, _ by: String) -> Shot? { UIImage(named: a).flatMap { store.add($0, who: "Riya", by: by, ofMe: true) } }
        let roll = store.roll, three = Set(roll.prefix(3).map(\.id))
        if go != "roll", go != "rolllit" { store.set(three, .printed) }
        if !["one", "onelit", "tally", "bare"].contains(go), let a = me("riyaflash", "Meera"), let b = me("riyasun", "Kabir") { store.set([a.id, b.id], .printed) }
        if !["bare", "make0"].contains(go) { store.addToDraft(three); store.draft.headline = "Everybody\nblinked."; store.draft.line = "Eleven frames,\nno survivors." }
        if go == "full" || go == "published" || go.hasPrefix("at-") || go == "friend" || go == "read" {
            store.befriend("x", "Tara"); store.place("Anyone moved to Pune alone?")
            if let a = store.myAds.first { store.data.myAds?[0].replies = [Reply(from: "Tara", text: "Me, in 2023. Get a flat near a park.")]; _ = a }
            let i = store.publish(); if go == "published" { router.out = i }
            var t = i; t.id = UUID(); t.ownerID = "x"; t.owner = "Tara"; t.number = 3; t.pappedBy = 9; t.caught = 5; t.masthead = "Tara"; t.ink = .yellow; t.headline = "Late, but\nworth it."; t.date = Date().addingTimeInterval(-3600); t.ads = [Ad(text: "A dentist who doesn't rush you?")]
            store.data.issues = store.issues + [t]
            store.addToDraft(three)
        }
        if go.hasPrefix("ex-") { store.data.shots = []; store.data.draft = nil; store.seed() }
        switch go {
        case "join": store.data.joined = false
        case "camera": router.capture = .camera(nil)
        case "catch": router.capture = .camera("Kabir")
        case "roll", "rolllit": router.capture = .darkroom(roll)
        case "one", "onelit", "tally": if let s = me("riyasun", "Kabir") { router.capture = .darkroom([s]) }
        case "you", "bare": router.tab = .you
        case "you2": router.tab = .you
        case "people": store.befriend("x", "Tara"); router.tab = .people
        case "friend": router.tab = .people; router.go(.friend("x"))
        case "make", "make0", "cover", "picker": router.tab = .make
        case "story": router.tab = .make; if let s = store.draft.stories.first { router.go(.story(s.id)) }
        case "photo": if let s = store.printed.first { router.go(.photo(store.print(s))) }
        case "sheet": router.go(.sheet("Saturday dinner", Issue.example.stories[1].pics))
        case "read": if let i = store.mine.first { router.go(.read(i.id)) }
        case "thread": router.go(.thread)
        case "settings": router.tab = .you; router.go(.settings)
        default: break
        }
    }
    #endif
}

/// One navigation stack per tab. Photos and covers open out of the thing you touched.
struct Stack<C: View>: View {
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    let tab: Router.Tab
    @ObservedObject var nearby: Nearby
    @ViewBuilder var root: C
    @Namespace private var ns
    var body: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            root.navigationDestination(for: Route.self) { r in
                Group {
                    switch r {
                    case .read(let id): Reader(id: id).zoomTo(id.uuidString)
                    case .photo(let p): PhotoScreen(print: p).zoomTo(p.id)
                    case .sheet(let t, let p): SheetScreen(title: t, pics: p)
                    case .friend(let id): FriendScreen(id: id, nearby: nearby)
                    case .thread: Thread()
                    case .settings: SettingsScreen()
                    case .story(let id): StoryEditor(id: id)
                    }
                }.toolbarBackgroundVisibility(.hidden, for: .navigationBar).toolbarTitleDisplayMode(.inline)
            }
        }.environment(\.ns, ns).tint(.ink)
    }
}

/// You're famous to twelve people. Your name is written on the photo as you type it.
struct Join: View {
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    var done: (String) -> Void
    @State private var name = ""
    @State private var strobe = 0.0
    @State private var out = false
    @FocusState private var typing: Bool

    var body: some View {
        let w = screen.size.width
        Page {
            ZStack(alignment: .top) {
                Color.paper
                ZStack {
                    card("meera", "", w * 0.52).rotationEffect(.degrees(out ? -9 : -2)).offset(x: out ? -w * 0.33 : 0, y: 26)
                    card("kabir", "", w * 0.52).rotationEffect(.degrees(out ? 10 : 2)).offset(x: out ? w * 0.34 : 0, y: 12)
                    card("riyaflash", name.trimmed.isEmpty ? "no photos please" : name, w * 0.64).overlay { Color.white.opacity(strobe) }.rotationEffect(.degrees(-2))
                }.frame(width: w).padding(.top, typing ? -150 : screen.top + 18)
                VStack(spacing: 0) {
                    Text("Papped").font(.fig(19)).padding(.bottom, 6)
                    Text("You're famous to\ntwelve people.").font(.fig(43)).tracking(-1.5).lineSpacing(-6).fixedSize(horizontal: false, vertical: true)
                    Text("A weekly magazine of you and\nyour friends, shot by each other.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.top, 10)
                }.multilineTextAlignment(.center).foregroundStyle(Color.ink).frame(maxWidth: .infinity).padding(.top, screen.size.height * (typing ? 0.27 : 0.55)).expose(0.35)
            }.frame(width: w, height: screen.size.height).clipped().physical()
        } glass: {
            VStack(spacing: 10) {
                Spacer()
                HStack(spacing: 10) {
                    TextField("", text: $name, prompt: Text("Your name").foregroundStyle(Color.soft)).font(.fig(19)).focused($typing).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done).onSubmit(go).padding(.horizontal, 22).frame(height: 56).glassEffect(.regular.interactive(), in: .capsule).accessibilityLabel("Your name")
                    Button(action: go) { Text("Start").font(.fig(18)).foregroundStyle(Color.paper).padding(.horizontal, 10).frame(minHeight: 44) }.buttonStyle(.glassProminent).tint(.ink)
                }
                Button("Skip") { done("You") }.font(.fig(16)).foregroundStyle(Color.soft).frame(minHeight: 44)
            }.padding(.horizontal, 22).padding(.bottom, typing ? 4 : 8).expose(0.7)
        }
        .animation(.settle, value: typing)
        .task {
            withAnimation(.timingCurve(0.16, 0.7, 0.1, 1, duration: 1.5).delay(0.25)) { out = true }
            guard !calm else { return }; try? await Task.sleep(for: .seconds(1.5)); strobe = 0.95; withAnimation(.easeOut(duration: 1)) { strobe = 0 }
        }
    }
    private func card(_ a: String, _ t: String, _ w: CGFloat) -> some View {
        PrintCard(print: Print(id: a, asset: a, caption: t, focus: .init(x: 0.5, y: 0.25)), height: w * 1.2).frame(width: w)
    }
    private func go() { let n = name.trimmed; if n.isEmpty { typing = true } else { typing = false; done(n) } }
}
extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
