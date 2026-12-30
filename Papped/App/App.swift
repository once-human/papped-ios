import SwiftUI
import WidgetKit

@main struct PappedApp: App {
    @State private var store = Store()
    @State private var router = Router()
    var body: some Scene { WindowGroup { Root().environment(store).environment(router).preferredColorScheme(.light) } }
}

/// Every place a tab can push to.
enum Route: Hashable {
    case read(UUID), photo(Print), sheet(String, [Pic]), friend(String), pap(Pap), person(String), settings, real, story(UUID), event(
        String), frame(
            String, String)
}

/// Where you are: the selected tab, a path for each tab, and anything covering the whole screen.
@Observable final class Router {
    enum Tab: Hashable { case issue, people, make, you, camera }
    enum Capture: Equatable { case camera(String?), darkroom([Shot]) }
    var tab = Tab.issue
    var paths: [Tab: [Route]] = [:]
    var capture: Capture?
    var out: Article?
    /// The event the camera is open at, if there is one, and whether its "Add yours" sheet is up.
    var event: String?
    var adding = false
    func go(_ r: Route) { paths[tab, default: []].append(r) }
    func back() { _ = paths[tab]?.popLast() }
    func open(_ c: Capture?) { if c == nil { event = nil }; withAnimation(.easeInOut(duration: 0.65)) { capture = c } }
    func home(_ t: Tab) { paths[t] = []; tab = t }
}

/// Wires the camera, nearby friends and saved data together, and decides between sign-up and the tabs.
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
            Color.clear.onGeometryChange(for: Screen.self) { g in
                Screen(
                    size: CGSize(width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom),
                    top: g.safeAreaInsets.top, bottom: g.safeAreaInsets.bottom)
            } action: {
                if $0.bottom < 120 { screen = $0 }
            }
            #if DEBUG
                if Camera.testScreen == "widget" { WidgetPreview().zIndex(9) }
            #endif
            if store.data.joined {
                tabs.transition(.opacity)
            } else {
                SignUp(start: ["pass": .pass][Camera.isTest ? Camera.testScreen ?? "" : ""] ?? .welcome) {
                    n, adult in
                    withAnimation(.easeInOut(duration: 0.8)) {
                        store.data.name = n; store.data.adult = adult; store.data.joined = true; store.seed(); store.setNight()
                    }
                }.transition(.opacity)
            }
            if let c = router.capture { capture(c).transition(.opacity).zIndex(2) }
            if let i = router.out { Out(issue: i).transition(.opacity).zIndex(3) }
        }.id(step)
            .environment(\.screen, screen).statusBarHidden()
            .onAppear {
                #if DEBUG
                    openForTest()
                    if ProcessInfo.processInfo.arguments.contains("-tour") { tour() }
                    // The real camera, not the stand-in photos.
                    if ProcessInfo.processInfo.arguments.contains("-live") { router.capture = .camera(nil) }
                #endif
                nearby.desk = store; store.dropOld()
            }
            .onChange(of: phase, initial: true) { _, p in if p == .active { store.setNight() } }
            .onChange(of: wantsNearby, initial: true) { _, on in on ? nearby.start() : nearby.stop() }
            .onChange(of: store.data.mail) { _, _ in nearby.flush() }
            .onChange(of: store.tray, initial: true) { _, s in stock(s) }
            .onOpenURL { u in
                // Tapping the widget opens the photo it was showing.
                guard store.data.joined, u.host() == "pap", let p = store.feed.first(where: { $0.id.uuidString == u.lastPathComponent })
                else {
                    return
                }
                router.capture = nil; router.home(.issue); router.go(.pap(p))
            }
            .alert(
                "\(nearby.ask?.name ?? "Someone") wants to be friends", isPresented: Binding(get: { nearby.ask != nil }, set: { _ in }),
                presenting: nearby.ask
            ) { a in
                Button("Add them") { a.answer(true) }; Button("Not now", role: .cancel) { a.answer(false) }
            } message: { a in
                Text("Check that both phones say \(a.code). Then you'll get each other's photos and articles.")
            }
            .onChange(of: wantsCamera, initial: true) { _, on in on ? camera.start() : camera.stop() }
    }
    /// Puts the latest photos of friends where the Home Screen widget can see them.
    private func stock(_ s: [WidgetShelf.Item]) {
        guard !Camera.isTest, let tray = WidgetShelf() else { return }
        let feed = store.feed
        if tray.put(
            s,
            image: { i in
                feed.first { $0.id == i.id }.flatMap { p in p.asset.flatMap { UIImage(named: $0) } ?? p.file.flatMap(store.image) }
            })
        {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    /// Looks for people once you've opened People, or once you have friends to find.
    private var wantsNearby: Bool {
        phase == .active && store.data.joined && !Camera.isTest && store.data.hidden != true
            && (router.tab == .people || !store.friends.isEmpty)
    }
    private var wantsCamera: Bool { if phase == .active, case .camera = router.capture { return true }; return false }

    private var tabs: some View {
        TabView(
            selection: Binding(
                get: { router.tab },
                set: { t in
                    if t == .camera { router.open(.camera(nil)) } else if t == router.tab { router.paths[t] = [] } else { router.tab = t }
                })
        ) {
            Tab("Home", systemImage: "house", value: Router.Tab.issue) { Stack(tab: .issue, nearby: nearby) { HomeScreen() } }
            Tab("People", systemImage: "person.2", value: Router.Tab.people) {
                Stack(tab: .people, nearby: nearby) { PeopleScreen(nearby: nearby) }
            }
            Tab("Create", systemImage: "square.and.pencil", value: Router.Tab.make) { Stack(tab: .make, nearby: nearby) { MakeScreen() } }
            Tab("You", systemImage: "person.crop.circle", value: Router.Tab.you) { Stack(tab: .you, nearby: nearby) { YouScreen() } }
                .badge(store.waiting.count)
            Tab("Camera", systemImage: "camera.fill", value: Router.Tab.camera, role: .search) { Color.film.ignoresSafeArea() }
        }
        .tint(.flashRed).tabBarMinimizeBehavior(.onScrollDown)
    }

    @ViewBuilder private func capture(_ c: Router.Capture) -> some View {
        switch c {
        case .camera(let by):
            CameraScreen(
                camera: camera, catcher: by, event: router.event.flatMap(store.event), develop: { router.open(.darkroom($0)) },
                cancel: { router.open(nil) },
                openLast: { s in
                    router.home(.you); router.go(.photo(store.print(s))); router.open(nil)
                })
        case .darkroom(let shots):
            Darkroom(
                shots: shots, finish: { router.open(nil) },
                toArticle: {
                    if router.event == nil {
                        router.home(.make); router.open(nil)
                    } else {
                        router.open(nil);
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(750)); router.adding = true
                        }
                    }
                })
        }
    }
    #if DEBUG
        /// Walks through its own screens and saves a picture of each, of this app only.
        private func tour() {
            let a = ProcessInfo.processInfo.arguments,
                list = a[(a.firstIndex(of: "-tour")! + 1)...].first?.split(separator: ",").map(String.init) ?? []
            let dir = URL.documentsDirectory.appending(path: "tour"); try? FileManager.default.removeItem(at: dir);
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            Task { @MainActor in
                for (n, g) in list.enumerated() {
                    store.startOver(); router.paths = [:]; router.tab = .issue; router.capture = nil; router.out = nil
                    Camera.testScreen = g; openForTest(); step = n + 1
                    try? await Task.sleep(for: .milliseconds(g == "published" ? 3600 : 2600))
                    guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else {
                        continue
                    }
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1.5
                    let i = UIGraphicsImageRenderer(bounds: w.bounds, format: f).image { _ in
                        w.drawHierarchy(in: w.bounds, afterScreenUpdates: false)
                    }
                    try? i.jpegData(compressionQuality: 0.85)?.write(to: dir.appending(path: g + ".jpg"))
                    w.rootViewController?.presentedViewController?.dismiss(animated: false)
                }
                if let i = store.stand.first, let u = Press.pdf(i, store: store, screen: screen) {
                    try? FileManager.default.copyItem(at: u, to: dir.appending(path: "article.pdf"))
                }
                try? Rehearsal.run().write(to: dir.appending(path: "rehearsal.txt"), atomically: true, encoding: .utf8)
                try? Data().write(to: dir.appending(path: "done"))
            }
        }
        private func friendForTest() -> String {
            let i = Identity(); store.befriend(i.card, "Tara"); return i.id
        }
        /// Opens one screen directly, with stand-in photos, so it can be checked on a real phone.
        private func openForTest() {
            guard Camera.isTest, let go = Camera.testScreen else { return }
            store.setNight(); store.data.name = "Riya"; store.data.joined = true; store.data.crew = ["Kabir", "Meera", "Aisha"]
            for (i, a) in ["hiding", "redcup", "trees", "hills"].enumerated() {
                if let u = UIImage(named: a), let p = Camera.print(u, mono: i == 2) {
                    _ = store.add(p, who: ["Meera", "Kabir", "Aisha", "Kabir"][i], by: "Riya", ofMe: false)
                }
            }
            func me(_ a: String, _ by: String) -> Shot? { UIImage(named: a).flatMap { store.add($0, who: "Riya", by: by, ofMe: true) } }
            let roll = store.roll, three = Set(roll.prefix(3).map(\.id))
            if go != "roll", go != "rolllit" { store.set(three, .printed) }
            if !["one", "onelit", "tally", "bare"].contains(go), let a = me("seaside", "Meera"), let b = me("shore", "Kabir") {
                store.set([a.id, b.id], .printed)
            }
            if !["bare", "make0"].contains(go) {
                store.addToDraft(three); store.draft.headline = "Everybody\nblinked."; store.draft.line = "Eleven frames,\nno survivors."
            }
            if go == "full" || go == "published" || go.hasPrefix("at-") || go == "friend" || go == "read" {
                let tara = friendForTest();
                let i = store.publish(); if go == "published" { router.out = i }
                var t = i; t.id = UUID(); t.ownerID = tara; t.owner = "Tara"; t.pappedBy = 9; t.caught = 5;
                t.masthead = "Tara"; t.ink = .yellow; t.headline = "Late, but\nworth it."; t.date = Date().addingTimeInterval(-3600);
                store.data.issues = store.issues + [t]
                store.addToDraft(three)
            }
            if go.hasPrefix("ex-") { store.data.shots = []; store.data.draft = nil; store.seed() }
            switch go {
            case "join", "pass": store.data.joined = false
            case "real": router.tab = .you; router.go(.real)
            case "camera": router.capture = .camera(nil)
            case "event", "event2", "event3", "eventend", "eventadd", "eventsoon", "eventover", "frame", "eventcam":
                store.setNight(); let e = go == "eventsoon" ? "gallery" : go == "eventover" ? "supper" : "fred"
                for (n, a) in ["cup", "redhands", "crowd"].enumerated() {
                    if let u = UIImage(named: a), let p = Camera.print(u, mono: false),
                        let s = store.add(p, who: Event.night, by: "Riya", ofMe: false, event: "fred")
                    {
                        store.set([s.id], .sheet); if n == 0 { store.post(s.id, to: "fred") }
                    }
                }
                router.go(.event(e)); if go == "frame" { router.go(.frame("fred", "fred-61")) }
                if go == "eventcam" { router.event = "fred"; router.capture = .camera(nil) }
            case "catch": router.capture = .camera("Kabir")
            case "roll", "rolllit": router.capture = .darkroom(roll)
            case "one", "onelit", "tally": if let s = me("shore", "Kabir") { router.capture = .darkroom([s]) }
            case "you", "bare": router.tab = .you
            case "you2": router.tab = .you
            case "people", "wanted": _ = friendForTest(); router.tab = .people
            case "friend": router.tab = .people; router.go(.friend(store.friends.first?.id ?? ""))
            case "make", "make0", "cover", "picker": router.tab = .make
            case "story": router.tab = .make; if let s = store.draft.stories.first { router.go(.story(s.id)) }
            case "photo": if let s = store.printed.first { router.go(.photo(store.print(s))) }
            case "sheet": router.go(.sheet("What we ate", Article.example.stories[1].pics))
            case "read": if let i = store.mine.first { router.go(.read(i.id)) }
            case "pap": router.go(.pap(store.feed.first { $0.asset == "redcup" } ?? store.feed[0]))
            case "person": router.go(.person("Zoya"))
            case "widget": store.data.joined = true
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
                    case .pap(let p): PapScreen(pap: p).zoomTo("pap-" + p.id.uuidString)
                    case .person(let n): PersonScreen(name: n)
                    case .settings: SettingsScreen()
                    case .real: RealScreen()
                    case .event(let id): EventScreen(id: id).zoomTo("event-" + id)
                    case .frame(let e, let f): FrameScreen(event: e, id: f).zoomTo(f)
                    case .story(let id): StoryEditor(id: id)
                    }
                }.toolbarBackgroundVisibility(.hidden, for: .navigationBar).toolbarTitleDisplayMode(.inline)
            }
        }.environment(\.ns, ns).tint(.ink)
    }
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
