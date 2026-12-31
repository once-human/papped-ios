import SwiftUI
import WidgetKit

@main struct PappedApp: App {
    @State private var store = Store()
    @State private var router = Router()
    @State private var online = Online()
    var body: some Scene { WindowGroup { Root().environment(store).environment(router).environment(online).preferredColorScheme(.light) } }
}

/// Every place a tab can push to.
enum Route: Hashable {
    case chat(String), compose, make, read(UUID), photo(Print), sheet(String, [Pic]), friend(String), pap(Pap), person(String), settings,
        picture, stickers,
        real, story(UUID), event(
            String), frame(
            String, String)
}

/// Where you are: the selected tab, a path for each tab, and anything covering the whole screen.
@Observable final class Router {
    enum Tab: Hashable { case issue, people, nights, you, camera, make }
    enum Capture: Equatable { case camera(String?), darkroom([Shot]) }
    var tab = Tab.issue
    /// Posting comes up over everything, from the camera or on its own. While it's up, that's where you are.
    var posting = false
    private var at: Tab { posting ? .make : tab }
    var paths: [Tab: [Route]] = [:]
    var capture: Capture?
    var out: Article?
    /// The event the camera is open at, if there is one, and whether its "Add yours" sheet is up.
    var event: String?
    var adding = false
    /// The "Add a friend" sheet, with whatever link opened it.
    struct Adding: Identifiable { let id = UUID(); var invite: Invite? }
    var adder: Adding?
    /// The friend the next photo is for, when the camera was opened from their profile.
    var aim: String?
    /// Something to say, already in the box when a chat opens: a photo, or a few words. It isn't sent until you send it.
    var enclose: UUID?
    var write: String?
    func pap(_ f: Friend) { aim = f.id; open(.camera(nil)) }
    /// A friend's link that was opened before signing up.
    var kept: Invite?
    /// The face check, when it's done after signing up.
    var checking = false
    /// Finishing sign-up, for someone who only looked around first.
    var joining = false
    /// Photos on their way to being a post, and how many have been posted, so the picker knows to empty itself.
    var picks: [Pick] = []
    var composed = 0
    var here: Route? { paths[at]?.last }
    func go(_ r: Route) { paths[at, default: []].append(r) }
    /// They're not a friend any more, so none of their pages are either.
    func leave(_ id: String) {
        for t in paths.keys { paths[t]?.removeAll { $0 == .friend(id) || $0 == .chat(id) } }
    }
    func back() { _ = paths[at]?.popLast() }
    func open(_ c: Capture?) { if c == nil { event = nil }; withAnimation(.easeOut(duration: c == nil ? 0.3 : 0.2)) { capture = c } }
    func home(_ t: Tab) {
        paths[t] = []; if t == .make { withAnimation(.settle) { posting = true }; return }
        // Posting is over, so the camera under it is too.
        if posting {
            withAnimation(.settle) {
                posting = false; capture = nil
            }
        }; tab = t
    }
}

/// Strangers nearby can read your name while "Add a friend" is open, or always, if you said so in Settings.
private struct Showing: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let nearby: Nearby
    func body(content: Content) -> some View {
        content.onChange(of: [router.adder != nil, store.data.hidden == false]) { _, v in
            store.adding = v[0]; nearby.rename()
        }
        // A real friend, not one of the made-up ones.
        .onChange(of: store.friends.filter { !$0.isExample }.count) { a, b in if b > a, store.data.joined { Feel.play(.meet) } }
    }
}

/// Wires the camera, nearby friends and saved data together, and decides between sign-up and the tabs.
struct Root: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Online.self) private var online
    @Environment(\.scenePhase) private var phase
    @StateObject private var camera = Camera()
    @StateObject private var nearby = Nearby()
    @State private var eye = Eye()
    @State private var pull = Pull()
    /// The photo drawer is there whenever the camera is just the camera.
    private var drawer: Bool { router.capture == .camera(nil) && router.event == nil }
    static func peek(_ s: Screen) -> CGFloat { 68 + s.bottom * 0.7 }
    @State private var screen = Screen()
    @State private var step = 0

    var body: some View {
        ZStack {
            Stock(.paper).ignoresSafeArea()
            // Measured on its own, so nothing on screen can change the measurement.
            Color.clear.onGeometryChange(for: Screen.self) { g in
                Screen(
                    size: CGSize(width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom),
                    top: g.safeAreaInsets.top, bottom: g.safeAreaInsets.bottom)
            } action: {
                if $0.bottom < 120 { screen = $0 }
            }
            #if DEBUG
                if let f = Camera.testScreen, f.hasPrefix("flat-") { SheetSheet(which: f).id(step).zIndex(9) }
                if let f = Camera.testScreen, f.hasPrefix("set-") { NavigationStack { SetTest(which: f) }.id(step).zIndex(9) }
                if Camera.testScreen == "icons" { IconSheet().zIndex(9) }
                if Camera.testScreen == "widget" { WidgetPreview().zIndex(9) }
            #endif
            if store.data.joined {
                tabs.transition(.opacity)
            } else {
                SignUp(
                    start: ["phone": .phone, "pass": .name, "face": .face, "picture": .face, "line": .line][
                        Camera.isTest ? Camera.testScreen ?? "" : ""]
                        ?? .welcome
                ) { guest in
                    withAnimation(.easeInOut(duration: 0.8)) {
                        if guest { store.data.name = "You" }; store.startKey(); store.data.joined = true; store.seed(); store.setNight()
                        // A guest's phone has nothing online to put back. If there turns out to be something, the first round finds it.
                    }
                    if let i = router.kept { router.kept = nil; router.adder = .init(invite: i) }
                }.transition(.opacity)
            }
            if let c = router.capture { capture(c).modifier(Behind()).underClock().transition(.opacity).zIndex(2) }
            if router.posting || drawer {
                Drawer(peek: drawer ? Self.peek(screen) : 0) { Stack(tab: .make, nearby: nearby) { PostScreen() } }.transition(
                    .move(edge: .bottom)
                ).zIndex(2.5)
            }
            if let i = router.out { Out(issue: i).transition(.opacity).zIndex(3) }
        }.id(step)
            .environment(\.screen, screen).environment(eye).environment(pull).environment(\.paper, [0, 0.4, 0.72][store.data.paper ?? 2])
            .environment(\.printed, store.data.printed == true)
            .onChange(of: store.data.feel, initial: true) { _, v in Feel.strength = Swift.Float(v ?? 12) / 12 }.onChange(
                of: store.data.quietScroll, initial: true
            ) { _, v in Feel.scrolling = v != true }
            .onChange(of: router.posting, initial: true) { _, on in Clock.covered = on }
            .onAppear {
                #if DEBUG
                    openForTest()
                    if ProcessInfo.processInfo.arguments.contains("-tour") { tour() }
                    // The real camera, not the stand-in photos.
                    if ProcessInfo.processInfo.arguments.contains("-live") { router.capture = .camera(nil) }
                #endif
                Feel.warm(); Store.sweep(); store.sendHeld(); nearby.desk = store; store.dropOld(); online.attach(store)
                online.still = { [store] in MenuFace.still(store) }
                store.tell = { id, t in if store.data.shy == false { nearby.tell(id, typing: t); online.tell(id, typing: t) } }
            }
            .onChange(of: phase, initial: true) { _, p in
                if p == .active { if store.keyless { store.settleKey() }; store.setNight(); store.freshenCast() } else { store.flush() }
            }
            .alert("Your iPhone is full", isPresented: Binding(get: { store.noRoom }, set: { store.noRoom = $0 })) {
                Button("OK") {}
            } message: {
                Text("Papped couldn’t save the last thing. Make some room, or it won’t be here when you come back.")
            }
            .task(id: store.data.joined) {
                guard store.data.joined, !Camera.isTest else { return }
                // While it's being tried out, everyone starts with company. Once.
                if store.data.cast != true { withAnimation { store.bringCast() } }
                await store.recut(); await store.dressCast(); await store.chins()
            }
            .modifier(Showing(nearby: nearby)).modifier(FirstFlash(joined: store.data.joined)).onChange(of: wantsNearby, initial: true) {
                _, on in on ? nearby.start() : nearby.stop()
            }
            .onChange(of: wantsOnline, initial: true) { _, on in on ? online.start() : online.stop() }
            .onChange(of: store.data.mail) { _, _ in
                nearby.flush(); online.kick(); if !Camera.isTest { store.playCast() }
            }.onChange(of: store.data.pending) { _, _ in nearby.flush() }
            .onChange(of: store.tray, initial: true) { _, s in stock(s) }
            .onOpenURL { u in
                // A friend's link, or their code seen through the camera.
                if let i = Invite(u) {
                    // Not joined yet, so it waits until you have. It's probably why you're here.
                    if store.data.joined { router.capture = nil; router.adder = .init(invite: i) } else { router.kept = i }; return
                }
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
                Text("You’ll see each other’s posts, and you can chat.")
            }
            .sheet(item: Binding(get: { router.adder }, set: { router.adder = $0 })) { a in
                AddFriendSheet(invite: a.invite).environment(store).environment(online).environment(router).environment(\.screen, screen)
                    .preferredColorScheme(.light)
            }
            .fullScreenCover(isPresented: Binding(get: { router.checking }, set: { router.checking = $0 })) { recheck }
            .fullScreenCover(isPresented: Binding(get: { router.joining }, set: { router.joining = $0 })) {
                SignUp(start: .phone, close: { router.joining = false }) { _ in
                    router.joining = false; store.startKey()
                }.environment(store).environment(online).environment(\.screen, screen)
            }
            .onChange(of: wantsCamera, initial: true) { _, on in on ? camera.start() : camera.stop() }
    }
    private var recheck: some View {
        ZStack(alignment: .topLeading) {
            Stock(.paper).ignoresSafeArea()
            FaceFlow(only: true) { router.checking = false }.padding(.top, 60)
            Button {
                router.checking = false
            } label: {
                Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28)
            }.buttonStyle(.glass).padding(.horizontal, 16).accessibilityLabel("Close")
        }.environment(store).environment(online).environment(\.screen, screen)
    }
    private var wantsOnline: Bool { phase == .active && store.data.joined && !Camera.isTest && online.exists }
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
        phase == .active && store.data.joined && !Camera.isTest
            && (router.tab == .people || !store.friends.isEmpty || store.data.pending?.isEmpty == false)
    }
    private var wantsCamera: Bool { if phase == .active, !router.posting, case .camera = router.capture { return true }; return false }

    private var tabs: some View {
        TabView(
            selection: Binding(
                get: { router.tab },
                set: { t in
                    if MenuBar.shared.helping { return }
                    if t == .camera {
                        Feel.play(.focus); router.open(.camera(nil))
                    } else if t == router.tab {
                        router.paths[t] = []
                    } else {
                        router.tab = t
                    }
                })
        ) {
            Tab(value: Router.Tab.issue) {
                Stack(tab: .issue, nearby: nearby) { HomeScreen() }
            } label: {
                Image(MenuIcon.home).accessibilityLabel("Home")
            }
            Tab(value: Router.Tab.people) {
                Stack(tab: .people, nearby: nearby) { FriendsScreen(nearby: nearby) }
            } label: {
                Image(MenuIcon.friends).accessibilityLabel("Friends")
            }.badge(store.unreadChats + online.asks.count)
            Tab(value: Router.Tab.camera) {
                Color.film.ignoresSafeArea()
            } label: {
                Image(MenuIcon.post).accessibilityLabel("Post, opens the camera")
            }
            Tab(value: Router.Tab.nights) {
                Stack(tab: .nights, nearby: nearby) { NightsScreen() }
            } label: {
                Image(MenuIcon.nights).accessibilityLabel("Nights")
            }
            Tab(value: Router.Tab.you) {
                Stack(tab: .you, nearby: nearby) { YouScreen() }
            } label: {
                Image(uiImage: MenuIcon.you(store, router.tab == .you)).accessibilityLabel("You")
            }.badge(store.waiting.count)
        }
        .tint(.ink)
        // Out of the way as you scroll down, and back as soon as you scroll up.
        .tabBarMinimizeBehavior(.onScrollDown).onChange(of: router.tab) { _, _ in MenuBar.shared.reset() }.feel(.tab, router.tab)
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
        case .darkroom(let shots) where shots.first?.ofMe == true:
            Caught(shot: shots[0]) { router.open(nil) }.id(shots[0].id)
        case .darkroom(let shots):
            Darkroom(
                shots: shots, finish: { router.open(nil) },
                toArticle: {
                    if router.event == nil {
                        router.capture = nil; router.home(.make); router.go(.make)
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
                    store.startOver(); router.paths = [:]; router.tab = .issue; router.posting = false; router.capture = nil;
                    router.out = nil; router.adder = nil;
                    router.picks = []; pull.by = 0
                    Camera.testScreen = g; openForTest(); step = n + 1
                    try? await Task.sleep(
                        for: .milliseconds(
                            ["published", "maker", "icons", "cast3", "cast4", "cast6"].contains(g)
                                ? 4600 : g == "eye" ? 26000 : g == "join2" ? 5100 : 2900))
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
                try? "\(screen)".write(to: dir.appending(path: "screen.txt"), atomically: true, encoding: .utf8)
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
        /// A moving picture made from a still one, by rocking it from side to side. Made once, because cutting takes a moment.
        private static var reels: [String: (cut: Data, room: Data)] = [:]
        static func reel(_ a: String) -> (cut: Data, room: Data)? {
            if let r = reels[a] { return r }
            guard let u = UIImage(named: a), let f = PostScreen.faces(u).max(by: { $0.width < $1.width }) else { return nil }
            let r = CGRect(
                x: f.minX * u.size.width, y: f.minY * u.size.height, width: f.width * u.size.width, height: f.height * u.size.height)
            let s = Scissors.cut(
                (0..<Flip.most).compactMap { i in Scissors.crop(u, around: r.offsetBy(dx: r.width * 0.1 * sin(Double(i) / 2.5), dy: 0)) })
            reels[a] = s; return s
        }
        /// Friends, chats, posts and requests, all made up.
        private func social(_ go: String) {
            let flips = ["Kabir": Self.reel("redcup"), "Meera": Self.reel("saree")].compactMapValues { $0 }
            func friend(_ n: String, _ face: String) -> Friend {
                let i = Identity(); store.befriend(i.card, n); let f = store.friends.last!
                store.newArrival(
                    Note(
                        kind: .me,
                        facts: Facts(
                            name: n, username: n.lowercased(), papped: 7, caught: 4,
                            portrait: UIImage(named: face)?.jpegData(compressionQuality: 0.8), faced: .now, faces: true,
                            sheet: flips[n]?.cut,
                            flip: flips[n].map { _ in Flip(back: n == "Meera" ? .pink : .blue, live: true) }, find: true)), from: f)
                return store.friends.last!
            }
            let t = friend("Tara", "blue"), k = friend("Kabir", "redcup"), m = friend("Meera", "saree")
            if let p = UIImage(named: "seaside") { store.setPortrait(p) }; store.data.username = "riya"
            if let r = Self.reel("seaside") {
                store.setFlip(r, count: Flip.most, live: true); if go == "mypic" || go == "cast4" { store.back(.red) }
            }
            func pap(_ f: Friend, _ a: [String], _ words: String, _ taken: Bool) -> Pap {
                let ids = a.map { _ in UUID() },
                    p = Pap(
                        id: UUID(), who: f.name, by: "", date: .now.addingTimeInterval(-900), file: ids[0], more: Array(ids.dropFirst()),
                        text: words, tags: [Named(id: m.id, name: "Meera", ok: true)], taken: taken)
                store.receive(
                    Note(
                        kind: .pap, pap: p,
                        photos: Dictionary(
                            uniqueKeysWithValues: zip(
                                ids.map(\.uuidString), a.compactMap { UIImage(named: $0)?.jpegData(compressionQuality: 0.9) }))),
                    from: f.id, by: nil)
                return store.pap(p.id) ?? p
            }
            let p = pap(t, ["seaside", "hills"], "Last one before the trains start again.", true)
            func lively() -> [Message] {
                var a = Message(text: "who took this", date: .now.addingTimeInterval(-900), mine: false); a.marks = ["me": "😂"]
                var b = Message(text: "", date: .now.addingTimeInterval(-860), mine: true); b.file = UUID()
                if let u = UIImage(named: "trees"), let (v, d) = Negative.save(u, side: 1200) { _ = store.write(d, b.file!, v) };
                b.marks = ["them": "🔥", "me": "👀"]
                var c = Message(text: "me. obviously", date: .now.addingTimeInterval(-800), mine: true); c.reply = a.id; c.edited = true
                var e = Message(text: "", date: .now.addingTimeInterval(-500), mine: false); e.file = UUID()
                if let d = flips["Meera"]?.cut { _ = store.write(d, e.file!); e.flip = Flip(cut: e.file, back: .none) }
                return [a, b, c, e, Message(text: "🔥🔥", date: .now.addingTimeInterval(-400), mine: true)]
            }
            store.data.chats = [
                t.id: [
                    Message(text: "are you still at the beach", date: .now.addingTimeInterval(-700), mine: false),
                    Message(text: "yes and I’m not leaving", date: .now.addingTimeInterval(-640), mine: true, pap: p.id),
                    Message(text: "save me a chair", date: .now.addingTimeInterval(-60), mine: false),
                ], m.id: lively(), k.id: [Message(text: "Sunday?", date: .now.addingTimeInterval(-7200), mine: true)],
            ]
            store.data.remarks = [
                Remark(
                    pap: p.id, byID: m.id, by: "Meera", text: "I have sand in places I didn’t know I had",
                    date: .now.addingTimeInterval(-300)),
                Remark(pap: p.id, byID: store.identity.id, by: "Riya", text: "worth it", date: .now.addingTimeInterval(-200)),
                Remark(pap: p.id, byID: k.id, by: "Kabir", text: "🔥", date: .now.addingTimeInterval(-190)),
                Remark(pap: p.id, byID: store.identity.id, by: "Riya", text: "😭", date: .now.addingTimeInterval(-100)),
            ]
            switch go {
            case "chat": router.tab = .people; router.go(.chat(t.id))
            case "alone": store.data.friends = []; store.data.paps = []; store.data.chats = nil; Camera.testScreen = "at-around"
            case "alone2": store.data.friends = []; store.data.chats = nil; router.tab = .people
            case "cast", "cast1", "cast2", "cast3", "cast4", "cast5", "cast6", "cast7", "cast8", "cast9", "nights", "find", "said", "react",
                "at-write", "at-note", "maker":
                store.data.friends = []; store.data.paps = []; store.data.chats = nil; store.data.remarks = nil; store.data.issues = nil
                store.bringCast()
                for a in ["redcup", "petals", "keys"] { if let u = UIImage(named: a), let d = Scissors.sticker(u) { store.addSticker(d) } }
                if let d = Scissors.written("absolutely not", Ink.red.color) { store.addSticker(d) }
                for (n, p) in Cast.people.enumerated() where p.face != nil {
                    if let r = Self.reel(p.face!) {
                        let c = UUID(); if store.write(r.cut, c) { store.data.friends?[n].flip = Flip(cut: c, back: p.back) }
                    }
                }
                switch go {
                case "cast": Camera.testScreen = "at-around"
                case "nights", "find": router.tab = .nights
                case "said", "react":
                    if let p = store.feed.first(where: { $0.owner == Cast.id(go == "said" ? "Aisha" : "Dev") }) { router.go(.pap(p)) }
                case "maker": Camera.testScreen = "maker"; router.tab = .you; router.go(.stickers)
                case "cast9": store.data.chats = (store.data.chats ?? [:]); router.tab = .people; Camera.testScreen = "everyone"
                case "cast1": router.tab = .people
                case "cast2":
                    if let s = store.stickers.first { store.send(s, to: Cast.id("Aisha")) }; router.tab = .people;
                    router.go(.chat(Cast.id("Aisha")))
                case "cast3": router.tab = .people; router.go(.friend(Cast.id("Dev")))
                case "cast4": router.tab = .you
                case "cast5": router.tab = .you; router.go(.picture)
                case "cast6": router.tab = .you; router.go(.stickers)
                case "cast7": Camera.testScreen = "tray"; router.tab = .people; router.go(.chat(Cast.id("Kabir")))
                default: Camera.testScreen = "at-1"
                }
            case "around": Camera.testScreen = "at-around"; store.present[m.id] = Presence(until: .distantFuture, typing: true)
            case "chat2": store.present[m.id] = Presence(until: .distantFuture, typing: true); router.tab = .people; router.go(.chat(m.id))
            case "hold": Camera.testScreen = "hold"; router.tab = .people; router.go(.chat(m.id))
            case "friends": router.tab = .people
            case "talk": router.go(.pap(p))
            case "asked": store.data.asks = [Ask(pap: p.id, from: t.id, sig: Data([1]))]; Camera.testScreen = "at-ask"
            case "add": router.adder = .init()
            case "invite":
                router.adder = .init(
                    invite: Invite(Invite.link(store)).map {
                        var i = $0; i.card = Identity().card; i.name = "Zoya"; return i
                    })
            case "you3":
                if let u = UIImage(named: "trees") { store.share([(u, true)], text: "Hands up", with: []) };
                if let u = UIImage(named: "thali") { store.share([(u, false), (u, false)], text: "Lunch", with: []) }; router.tab = .you;
                Camera.testScreen = "you2"
            case "you4": router.tab = .you
            case "friend2": router.tab = .people; router.go(.friend(k.id))
            case "set2": router.tab = .you; router.go(.settings)
            case "mypic": router.tab = .you; router.go(.picture)
            case "home2": Camera.testScreen = "at-1"
            case "picture": store.data.joined = false
            default:
                router.home(.make); let u = UIImage(named: "saree")!, v = UIImage(named: "thali")!
                router.picks = [Pick(id: "a", image: u, taken: true, faces: PostScreen.faces(u)), Pick(id: "b", image: v, taken: false)];
                router.go(.compose)
            }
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
            case "join", "phone", "pass", "face", "line": store.data.joined = false
            case "real": router.tab = .you; router.go(.real)
            case "since", "back", "owed":
                social("cast")
                if let k = store.friend(named: "Kabir"), let a = store.friend(named: "Aisha"), let d = store.friend(named: "Dev") {
                    store.tell(.kept, k, on: store.feed.first { $0.who == "Kabir" }?.id); store.tell(.stuck, d, on: store.own.last?.id, "😂")
                    store.tell(.answered, a, on: store.feed.first { $0.who == "Aisha" }?.id, "delete this or I swear")
                }
                if go == "owed" {
                    let id = friendForTest(); store.data.friends?.removeAll { $0.isExample }
                    if let n = store.friends.first(where: { $0.id == id })?.name {
                        for i in store.data.shots.indices where !store.data.shots[i].ofMe {
                            store.data.shots[i].who = n; store.data.shots[i].whoID = nil; store.data.shots[i].stage = .printed;
                            store.data.shots[i].date = .now.addingTimeInterval(-9 * 86400)
                        }
                    }
                }
                Camera.testScreen = go == "owed" ? "at-owed" : "at-" + go
            case "camera": router.capture = .camera(nil)
            case "ask", "ask2", "ask3": social("cast"); Camera.testScreen = go; router.tab = .issue; router.capture = .camera(nil)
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
            case "make", "make0", "cover", "picker": router.home(.make); router.go(.make)
            case "post": router.home(.make)
            case "mast0", "mast60", "mast110", "mast190": social("cast"); Camera.testScreen = go
            case "pull", "pulled":
                router.capture = .camera(nil); if go == "pull" { pull.by = -330 } else { router.home(.make) }
            case "join2": store.data.joined = false
            case "icons", "flat-write", "flat-read", "flat-react", "flat-send", "flat-tag": social("cast"); Camera.testScreen = go
            case "eye":
                // Only numbers are written down: how long it took and how many it chose. Never the photos.
                social("cast"); Camera.testScreen = "eye-now"
                Task { @MainActor in
                    let t = Date(); await eye.look(); let n = eye.nights
                    let s =
                        "seconds \(Int(-t.timeIntervalSinceNow * 10)) tenths, nights \(n.count), photos \(n.map(\.count)), chosen \(n.map(\.picks.count)), a year ago \(eye.then?.picks.count ?? 0)"
                    try? s.write(to: URL.documentsDirectory.appending(path: "tour/eye.txt"), atomically: true, encoding: .utf8)
                }
            case "nights", "find", "react", "said", "at-write", "at-note", "maker", "cast9", "compose", "alone", "alone2", "cast", "cast1",
                "cast2", "cast3", "cast4", "cast5", "cast6", "cast7", "cast8", "around",
                "chat", "chat2", "hold", "friends", "asked", "talk", "add", "invite", "you3", "you4", "friend2", "set2",
                "mypic", "home2", "picture":
                social(go)
            case "story": router.home(.make); router.go(.make); if let s = store.draft.stories.first { router.go(.story(s.id)) }
            case "photo": if let s = store.printed.first { router.go(.photo(store.print(s))) }
            case "sheet": router.go(.sheet("What we ate", Article.example.stories[1].pics))
            case "read": if let i = store.mine.first { router.go(.read(i.id)) }
            case "pap": router.go(.pap(store.feed.first { $0.asset == "redcup" } ?? store.feed[0]))
            case "person": router.go(.person("Zoya"))
            case "widget": store.data.joined = true
            case "settings": social("cast"); router.tab = .you; router.go(.settings)
            case let g where g.hasPrefix("set-"): social("cast"); Camera.testScreen = g
            case "bar1", "bar2", "bar3": social("cast"); router.tab = go == "bar1" ? .people : go == "bar2" ? .nights : .you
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
    // The menu itself is ink, so the red flash is the only red in it. Inside the pages, red means what it always has.
    var body: some View { pages.tint(.flashRed) }
    private var pages: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            root.navigationDestination(for: Route.self) { r in
                Group {
                    switch r {
                    case .chat(let id): ChatScreen(id: id)
                    case .compose: ComposeScreen()
                    case .make: MakeScreen()
                    case .read(let id): Reader(id: id).zoomTo(id.uuidString)
                    case .photo(let p): PhotoScreen(print: p).zoomTo(p.id)
                    case .sheet(let t, let p): SheetScreen(title: t, pics: p)
                    case .friend(let id): FriendScreen(id: id, nearby: nearby)
                    case .pap(let p): PapScreen(pap: p).zoomTo("pap-" + p.id.uuidString)
                    case .person(let n): PersonScreen(name: n)
                    case .settings: SettingsScreen()
                    case .picture: PictureScreen()
                    case .stickers: StickerScreen()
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

/// A camera goes off as you walk in. Once, the moment you join.
private struct FirstFlash: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let joined: Bool
    @State private var white = 0.0
    func body(content: Content) -> some View {
        content.overlay { Color.white.opacity(white).ignoresSafeArea().allowsHitTesting(false) }.onChange(of: joined) { _, on in
            guard on, !Camera.isTest else { return }; Feel.play(calm ? .done : .flash); guard !calm else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                white = 1; withAnimation(.easeOut(duration: 1)) { white = 0 }
            }
        }
    }
}
