import SwiftUI

/// Your friends, posted by their friends. The newest photo is always the front page.
struct HomeScreen: View {
    /// A photo or an article. Both arrive in the order they happened.
    private enum Item: Identifiable {
        case pap(Pap, Int), article(Article)
        var id: String {
            switch self {
            case .pap(let p, _): p.id.uuidString;
            case .article(let i): i.id.uuidString
            }
        }
        var date: Date {
            switch self {
            case .pap(let p, _): p.date;
            case .article(let i): i.date
            }
        }
    }
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var rise = Rise()
    /// The post it opened on, chosen again whenever you come back after a while.
    @State private var front: UUID?
    @State private var left: Date?
    @State private var flash = 0.0
    @Environment(Online.self) private var online
    @Environment(\.accessibilityReduceMotion) private var calm
    /// What happened while you were away, and one old photo. Both are chosen when you arrive, so they don't move while you're reading.
    @State private var since: [News] = []
    @State private var back: (shot: Shot, friend: Friend?)?
    @Environment(\.scenePhase) private var phase

    /// The example article sits after the third photo, wherever that is.
    private func items(_ feed: [Pap], but: UUID?) -> [Item] {
        var out = feed.filter { $0.id != but }.enumerated().map { Item.pap($1, $0) }
        for a in store.issues.sorted(by: { $0.date > $1.date }).reversed() {
            out.insert(.article(a), at: out.firstIndex { $0.date < a.date } ?? out.count)
        }
        if store.examples { out.insert(.article(.example), at: min(3, out.count)) }
        return out
    }
    var body: some View {
        let feed = store.data.newest == true ? store.feed : store.ranked, top = feed.first { $0.id == front } ?? feed.first
        ScrollViewReader { proxy in
            Page {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if let p = top {
                            cover(p).overlay { Color.white.opacity(flash).allowsHitTesting(false) }.id("cover")
                        } else {
                            empty.id("cover")
                        }
                        press.id("press")
                        ForEach(store.asks) { NameCard(ask: $0).id("ask") }
                        if let n = store.data.instead { CastGone(name: n) }
                        ForEach(store.owing.prefix(1), id: \.friend.id) {
                            OwedCard(friend: $0.friend, shots: $0.shots).padding(.top, 24).id("owed")
                        }
                        if !since.isEmpty { SinceYouLeft(news: since).id("since").onAppear { store.heard(since) } }
                        if store.data.noNow != true { Around().id("around") }
                        ForEach(items(feed, but: top?.id)) { i in
                            switch i {
                            case .pap(let p, let n): PapCard(pap: p, n: n)
                            case .article(let a): ArticleCard(article: a)
                            }
                        }
                        if !feed.isEmpty {
                            if let b = back { LookBack(shot: b.shot, friend: b.friend).id("back") }
                            end.id("end")
                        }
                    }
                }
                .scrollIndicators(.hidden).ignoresSafeArea(edges: .top).onPaper(grain: false)
                .onScrollPhaseChange { was, now in if was == .interacting, now != .interacting, rise.y < -Rise.pull { again() } }
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y
                } action: { _, y in
                    // Past this it's in place, so there's nothing left to move.
                    rise.to(min(Rise.far + 1, y)); rise.pass(y)
                }
                .task {
                    if Camera.isTest, let g = Camera.testScreen, g.hasPrefix("mast"), let y = Double(g.dropFirst(4)) {
                        try? await Task.sleep(for: .milliseconds(500)); rise.to(y)
                    }
                    guard Camera.isTest, let g = Camera.testScreen, g.hasPrefix("at-") || g.hasPrefix("ex-") else { return }
                    try? await Task.sleep(for: .milliseconds(600)); let k = String(g.dropFirst(3))
                    let list = items(store.feed, but: front); proxy.scrollTo(Int(k).flatMap { list[safe: $0]?.id } ?? k, anchor: .top)
                }
            } glass: {
                Masthead(rise: rise) { withAnimation(.spring(duration: 0.7, bounce: 0.05)) { proxy.scrollTo("cover", anchor: .top) } }
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .onAppear {
            if front == nil { front = store.nextFront() }; catchUp()
        }
        .onChange(of: phase) { _, p in
            if p == .background { left = .now; since = [] }
            if p == .active { catchUp() }
            if p == .active, let l = left, -l.timeIntervalSinceNow > 300 {
                left = nil; withAnimation(.easeInOut(duration: 0.6)) { front = store.nextFront() }
            }
        }
    }

    /// Pulled down far enough and let go. The flash goes off, and there's a different front page.
    private func again() {
        Feel.play(.flash); online.kick()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            flash = calm ? 0 : 0.95; front = store.nextFront(); catchUp(); withAnimation(.easeOut(duration: 0.7)) { flash = 0 }
        }
    }
    private func catchUp() {
        // Only what's new since the last time you looked. What you've already read this visit stays where it is.
        let new = store.news.filter { n in !since.contains { $0.id == n.id } }; if !new.isEmpty { since = new + since }
        if back == nil { back = store.lookBack() }
    }

    /// The front page writes itself, and it's never the same one twice running.
    private func cover(_ p: Pap) -> some View {
        var i = Article(); i.cover = p.pic; i.date = p.date;
        let who = store.isMine(p) ? "You" : p.who, said = p.text ?? ""
        // Said once. Whatever the headline doesn't tell you, the small line does.
        let quote = (4...34).contains(said.count), when = p.date.spoken
        i.headline = quote ? "\u{201C}\(said)\u{201D}" : p.posted ? "\(who)." : "\(who), \(p.how)."
        return ArticleCover(issue: i, note: quote ? "\(who), \(when)" : when.capitalizedFirst, titled: false).modifier(
            Slap(pap: p) { router.go(.pap(p)) }
        )
        .overlay { StuckOn(pap: p, size: 60, lead: 18, drop: -112, hint: true) }.zoomFrom("pap-" + p.id.uuidString)
    }
    private var empty: some View {
        ZStack(alignment: .bottomLeading) {
            Stock(.envelope)
            VStack(alignment: .leading, spacing: 16) {
                Color.clear.frame(height: 108)
                Spacer()
                Text("Nothing here. Yet.").font(.fig(50)).tracking(-1.8).lineHeight(.multiple(factor: 0.98))
                Text("Post something, or add the friends you’d show it to.").font(.fig(20))
                Button("Add a friend") { router.adder = .init() }.buttonStyle(InkButton())
            }.foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, screen.top + 6).padding(.bottom, 128)
        }.frame(width: screen.size.width, height: screen.size.height)
    }
    /// Only here when somebody has actually caught you.
    @ViewBuilder private var press: some View {
        if let s = store.waiting.first {
            VStack(alignment: .leading, spacing: 0) {
                Text("Stop press").font(.fig(27)).floatIn()
                Envelope(shot: s, more: store.waiting.count - 1) { router.open(.darkroom([s])) }.padding(.top, 26)
            }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 40).padding(.bottom, 56)
        }
    }
    private var end: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("You’re all\ncaught up.").font(.fig(64)).tracking(-2.8).lineHeight(.multiple(factor: 0.98)).floatIn()
            Text("That’s everything from your friends.").font(.fig(19, .regular)).foregroundStyle(Color.soft)
                .floatIn(0.1)
            Button("Open the camera") { router.open(.camera(nil)) }.buttonStyle(InkButton()).floatIn(0.2)
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 64)
    }
}

/// How far Home has moved, for the title and nothing else.
@MainActor @Observable final class Rise {
    static let far: CGFloat = 190
    private(set) var y: CGFloat = 0
    /// Out of the way while you read down, and back the moment you turn around. The same as the menu.
    private(set) var away = false
    @ObservationIgnored private var turn: CGFloat = 0
    /// How far down to pull before it counts.
    static let pull: CGFloat = 96
    @ObservationIgnored private var home = false
    @ObservationIgnored private var notch = 0
    func pass(_ v: CGFloat) {
        guard v > Self.far + 90 else { turn = v; if away { away = false }; return }
        // It takes a few points in the other direction, so a resting thumb doesn't make it flicker.
        if away {
            if v > turn { turn = v } else if turn - v > 8 { away = false; turn = v }
        } else {
            if v < turn { turn = v } else if v - turn > 24 { away = true; turn = v }
        }
    }
    func to(_ v: CGFloat) {
        if v != y { y = v }
        // Winding it up: firmer the further you pull, and a clear click once letting go means something.
        let n = v < 0 ? Int(-v / 14) : 0
        if n > notch { if -v >= Self.pull, CGFloat(notch) * 14 < Self.pull { Feel.play(.snap) } else { Feel.notch(-v / 130) } }
        if n > notch || n == 0 { notch = n }
        // It clicks into place at the top, and comes loose again without a sound.
        if !home, v >= Self.far { home = true; Feel.play(.tick) } else if home, v < Self.far * 0.8 { home = false }
    }
}
/// "Papped", once. Large across the photo, and as you scroll the same letters travel up and shrink until they're the header.
struct Masthead: View {
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    let rise: Rise
    var top: () -> Void
    var body: some View {
        let t = min(1, max(0, rise.y / Rise.far)), p = t * t * (3 - 2 * t)
        // Where it starts and ends, and it leaves more slowly than the photo does.
        let big = screen.top + 6 + 54, small = screen.top + 25, size = 1 + (0.27 - 1) * p, pulled = max(0, -rise.y) * 0.5
        let back = max(0, min(1, (t - 0.72) / 0.28))
        ZStack {
            Capsule().fill(.clear).frame(width: 118, height: 42).glassEffect(.regular, in: .capsule).opacity(back).scaleEffect(
                0.86 + 0.14 * back)
            Text("Papped").font(.fig(112, .semibold)).tracking(-8).lineLimit(1).minimumScaleFactor(0.3).foregroundStyle(Color.flashRed)
                .frame(
                    width: screen.size.width - 36, height: 108
                ).scaleEffect(size * (1 + pulled / 900)).frame(width: 118, height: 42)
        }.contentShape(Capsule()).onTapGesture {
            Feel.play(.wind); top()
        }.allowsHitTesting(t > 0.9 && !rise.away).opacity(rise.away ? 0 : 1).offset(y: rise.away && !calm ? -46 : 0)
            .animation(calm ? .easeOut(duration: 0.15) : .spring(duration: 0.32, bounce: 0.12), value: rise.away)
            .position(x: screen.size.width / 2, y: big + (small - big) * p + pulled).frame(
                width: screen.size.width, height: screen.size.height
            ).physical()
            .accessibilityElement().accessibilityLabel("Papped, back to the top").accessibilityAddTraits(.isButton).accessibilityAction(
                .default, top)
    }
}

/// Who's in it, how many people have said something, and whether it came straight from the camera.
struct PapFacts: View {
    @Environment(Store.self) private var store
    let pap: Pap
    var ink = Color.ink
    var body: some View {
        let who = (pap.tags ?? []).filter(\.ok).map(\.name)
        if !who.isEmpty || pap.taken == true {
            VStack(alignment: .leading, spacing: 7) {
                if !who.isEmpty { Text("with \(who.formatted(.list(type: .and)))").font(.pen(29)).lineLimit(1) }
                if pap.taken == true { TakenMark(ink: ink == .ink ? .pencil : ink) }
            }.padding(.top, 6)
        }
    }
}
/// "Riya put your name on a photo." Nobody else sees it until you say yes.
struct NameCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let ask: Ask
    @State private var sure = false
    var body: some View {
        if let p = store.pap(ask.pap) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Is this you?").font(.fig(50)).tracking(-2).minimumScaleFactor(0.7).lineLimit(1); Spacer();
                    WhoButton(id: p.owner, name: p.who) { FaceStamp(p, store, size: 56) }
                }
                Text(
                    ask.sig == nil
                        ? "A friend thinks you’re in \(p.who)’s photo."
                        : "\(p.who) posted this to their friends. Your name isn’t on it unless you say yes."
                ).font(.fig(18)).padding(.top, 6)
                Button {
                    router.go(.pap(p))
                } label: {
                    Photo(print: p.pic.print()).frame(width: screen.size.width * 0.56, height: screen.size.width * 0.66).padding(
                        [.horizontal, .top], 10
                    ).padding(.bottom, 38).background { Stock(.card).shadow(color: .black.opacity(0.3), radius: 10, y: 6) }.rotationEffect(
                        .degrees(-2))
                }.buttonStyle(Dips()).frame(maxWidth: .infinity).padding(.vertical, 24)
                Button("Yes, add my name") { say(.yes) }.buttonStyle(InkButton())
                HStack {
                    Button("Leave my name off") { say(.no) }; Spacer();
                    Button(ask.sig == nil ? "Ask \(p.who) to take it down" : "Take it down") { sure = true }
                }.font(.fig(17)).foregroundStyle(Color.ink).buttonStyle(Dips()).frame(minHeight: 50).padding(.horizontal, 6).padding(
                    .top, 4)
            }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 40).padding(.bottom, 24).background { Stock(.envelope) }
                .padding(
                    .bottom, 44
                )
                .confirmationDialog(
                    ask.sig == nil
                        ? "\(p.who) decides. They’ll know it was you who asked."
                        : "It comes off everyone’s phone as each one connects. \(p.who) will know it was you.", isPresented: $sure,
                    titleVisibility: .visible
                ) {
                    Button(ask.sig == nil ? "Ask \(p.who)" : "Take it down", role: .destructive) {
                        Feel.play(.tear); say(.down)
                    }
                }
        }
    }
    private func say(_ a: Store.Answer) { withAnimation(.settle) { store.answer(ask, a) } }
}

/// One photo in the feed. Three layouts in turn, so it reads like pages and not a list.
struct PapCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let pap: Pap
    let n: Int
    var body: some View {
        let w = screen.size.width, k = n % 3, tone: Tone = k == 2 ? [.red, .yellow, .black][(n / 3) % 3] : .paper
        VStack(alignment: .leading, spacing: 0) {
            switch k {
            case 0:
                photo(w, w * 1.25).burnIn(); words(.ink).padding(.horizontal, 20)
            case 1:
                VStack(alignment: .leading, spacing: 0) {
                    photo(w * 0.8 - 22, w * 0.95).padding([.horizontal, .top], 11); words(.ink).padding(.horizontal, 13).padding(.bottom, 6)
                }.frame(width: w * 0.8).background {
                    Stock(.card).shadow(color: .ink.opacity(0.28), radius: 1, y: 1).shadow(color: .ink.opacity(0.22), radius: 12, y: 8)
                }
                .rotationEffect(.degrees(n % 2 == 0 ? -1.4 : 1.5)).floatIn(x: n % 2 == 0 ? -30 : 30, y: 44, turn: 2)
                .frame(maxWidth: .infinity, alignment: n % 2 == 0 ? .leading : .trailing).padding(.horizontal, 22).padding(.vertical, 18)
            default:
                photo(w * 0.74, w * 0.92).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 54).burnIn()
                words(tone.text).padding(.horizontal, 20).padding(.bottom, 26)
            }
        }.padding(.bottom, k == 2 ? 0 : 34).padding(.top, k == 2 ? 20 : 0).background { if k == 2 { Stock(tone.color).padding(.top, 20) } }
            .padding(
                .bottom, k == 2 ? 44 : 0)
    }
    private func photo(_ w: CGFloat, _ h: CGFloat) -> some View {
        Photo(print: pap.pic.print()).frame(width: w, height: h).overlay(alignment: .topTrailing) {
            if pap.files.count > 1 {
                Text("1 of \(pap.files.count)").font(.pen(29)).foregroundStyle(Color.card).shadow(color: .black.opacity(0.7), radius: 4)
                    .padding(16)
            }
        }.modifier(Slap(pap: pap) { router.go(.pap(pap)) }).zoomFrom("pap-" + pap.id.uuidString)
            .accessibilityElement().accessibilityLabel("\(store.isMine(pap) ? "You" : pap.who), \(pap.how)").accessibilityAddTraits(
                .isButton
            )
            .overlay { StuckOn(pap: pap, size: 52, lead: 14, drop: 20) }.zIndex(1).onScrollVisibilityChange(threshold: 0.6) {
                if $0 { Feel.passing() }
            }
    }
    private func words(_ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: store.stuck(on: pap).isEmpty && store.isMine(pap) ? 12 : 30)
            WhoButton(id: store.isMine(pap) ? store.identity.id : pap.owner, name: pap.who) {
                HStack(spacing: 10) {
                    FaceStamp(pap, store, size: 44)
                    VStack(alignment: .leading, spacing: -4) {
                        Text(store.isMine(pap) ? "You" : pap.who).font(.pen(42)).lineLimit(1).minimumScaleFactor(0.6)
                        Text("\(pap.how) \(pap.date.spoken)").font(.fig(15, .regular)).opacity(ink == .ink ? 0.8 : 0.95).lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            if let t = pap.text, !t.isEmpty { Text(t).font(.fig(18)).lineLimit(4).padding(.top, 8) }
            PapFacts(pap: pap, ink: ink); Chatter(pap: pap, ink: ink)
        }.foregroundStyle(ink)
    }
}

struct ArticleCard: View {
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let article: Article
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                router.go(.read(article.id))
            } label: {
                MiniCover(issue: article, width: screen.size.width - 60).shadow(color: .black.opacity(0.35), radius: 16, y: 10)
            }.buttonStyle(Dips()).zoomFrom(article.id.uuidString)
            HStack {
                if article.isExample {
                    Text(article.byline).font(.fig(17))
                } else {
                    WhoButton(id: article.ownerID, name: article.owner) { Text(article.byline).font(.fig(17)) }
                }
                Spacer()
                Text(article.pics.count == 1 ? "1 photo" : "\(article.pics.count) photos").font(.pen(29))
            }
        }.foregroundStyle(Color.card).padding(.horizontal, 30).padding(.vertical, 48).background { Stock(.film) }.padding(.bottom, 44)
    }
}

/// "Aisha papped you, last night, 11.40." The print is already half out of its envelope.
struct Envelope: View {
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    let shot: Shot
    let more: Int
    var open: () -> Void
    @State private var up = false
    @State private var sweep: CGFloat = -0.6
    @State private var flood = false
    /// How far you've pulled the print out, and the drag of paper on paper as you do.
    @State private var pulled: CGFloat = 0
    @State private var rub = Feel.Drag()
    @State private var sway = Sway()
    private func out() {
        rub.stop(); Feel.play(.slide); withAnimation(.easeOut(duration: 0.26)) { pulled = 260 }
        withAnimation(.easeIn(duration: 0.36)) { flood = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { open() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            flood = false; pulled = 0
        }
    }
    var body: some View {
        let w = screen.size.width - 44
        ZStack(alignment: .bottom) {
            // Undeveloped, so there is nothing to see yet.
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color(red: 0.2, green: 0.13, blue: 0.09), Color(red: 0.1, green: 0.06, blue: 0.045)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            }
            .padding([.horizontal, .top], 11).background { Stock(.card) }.frame(width: w * 0.6, height: 210).shadow(
                color: .black.opacity(0.25), radius: 6, y: 3
            )
            .rotationEffect(.degrees(up ? 3.5 - Double(pulled) / 40 : 0)).offset(y: (up ? -172 : -40) - pulled)
            .highPriorityGesture(
                DragGesture(minimumDistance: 6).onChanged { g in
                    guard up, !flood else { return }; let d = max(0, -g.translation.height)
                    // It grips at first, then comes.
                    let to = d < 40 ? d * 0.5 : 20 + (d - 40) * 1.05;
                    if abs(to - pulled) > 0.5 { rub.move(0.25 + min(0.5, to / 200), rough: 0.55) }
                    pulled = to; if to > 118 { out() }
                }.onEnded { g in
                    rub.stop(); guard !flood else { return }
                    if g.predictedEndTranslation.height < -170 {
                        out()
                    } else {
                        Feel.play(.shut); withAnimation(.spring(duration: 0.35, bounce: 0.3)) { pulled = 0 }
                    }
                }
            )
            VStack(spacing: 6) {
                HStack(spacing: 12) {
                    FaceStamp(.name(shot.by), size: 58); Text("\(shot.by) papped you").font(.pen(56)).lineLimit(1).minimumScaleFactor(0.6)
                }
                Text(shot.date.spoken).font(.pen(34))
                Button {
                    out()
                } label: {
                    Text("Pull it out").font(.fig(18)).foregroundStyle(Color.paper).padding(.horizontal, 28).frame(minHeight: 52)
                        .background(
                            Color.ink, in: Capsule())
                }.buttonStyle(Dips()).padding(.top, 10)
                if shot.example == true || shot.via != nil || more > 0 {
                    Text(
                        more > 0
                            ? "and \(more) more waiting"
                            : shot.via.map { "carried here by \($0)" } ?? "an example, so you can see how it feels"
                    ).font(.fig(14, .regular))
                        .foregroundStyle(Color.soft).padding(.top, 4)
                }
            }.foregroundStyle(Color.ink).frame(width: w, height: 252)
                .background {
                    ZStack {
                        Color(red: 0.925, green: 0.898, blue: 0.839)
                        Canvas { c, s in
                            c.rotate(by: .degrees(-26))
                            for r in 0..<12 {
                                for k in 0..<8 {
                                    c.draw(
                                        Text("papped").font(.fig(19)).foregroundStyle(Color.ink.opacity(0.11)),
                                        at: CGPoint(x: CGFloat(k) * 104 - 190 + CGFloat(r % 2) * 52, y: CGFloat(r) * 44))
                                }
                            }
                        }
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.7), .clear], startPoint: .init(x: sweep, y: 0),
                            endPoint: .init(x: sweep + 0.5, y: 0.6))
                    }
                }.shadow(color: .black.opacity(0.28), radius: 12, y: 8)
            Circle().fill(Color(red: 0.72, green: 0.09, blue: 0.04)).frame(width: 60, height: 60).scaleEffect(flood ? 34 : 0.01).opacity(
                flood ? 1 : 0
            ).offset(y: -70).allowsHitTesting(false)
        }
        .frame(width: w, height: 390, alignment: .bottom).rotation3DEffect(
            .degrees(calm ? 0 : sway.x * 7), axis: (0, 1, 0), perspective: 0.5
        ).rotation3DEffect(.degrees(calm ? 0 : -sway.y * 5), axis: (1, 0, 0), perspective: 0.5).rotationEffect(
            .degrees(-1.4 + (calm ? 0 : sway.x * 1.5))
        )
        .onScrollVisibilityChange(threshold: 0.1) { $0 && !calm ? sway.start() : sway.stop() }.onDisappear { sway.stop() }.floatIn(
            y: 46, turn: -1.5
        ).zIndex(5)
        .onScrollVisibilityChange(threshold: 0.45) { v in
            guard v, !up else { return }
            withAnimation(calm ? nil : .timingCurve(0.16, 0.7, 0.1, 1, duration: 1.7).delay(0.45)) { up = true }
            if !calm { withAnimation(.easeInOut(duration: 1.5).delay(1)) { sweep = 1.4 } }
        }
        .feel(.slide, up)
    }
}
