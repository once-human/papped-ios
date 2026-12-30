import SwiftUI

/// The front of a magazine. Pass `edit` and every word on it can be typed over where it sits.
struct IssueCover: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let issue: Issue
    var edit: Binding<Issue>?
    var prompts = false
    /// Moves the title down when there are buttons above it.
    var drop: CGFloat = 0

    var body: some View {
        let s = screen.size, tone = issue.lightText ? Color.card : Color.ink
        ZStack(alignment: .top) {
            Group {
                if let c = issue.cover {
                    Photo(print: c.print())
                } else {
                    LinearGradient(colors: [.envelope, Color(red: 0.86, green: 0.55, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                }
            }.modifier(Parallax(on: edit == nil && !still))
            if issue.cover != nil, issue.lightText {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(issue.layout == .high ? 0.5 : 0.04), location: 0), .init(color: .clear, location: 0.5),
                        .init(color: .black.opacity(issue.layout == .high ? 0.2 : 0.74), location: 0.86),
                    ], startPoint: .top, endPoint: .bottom
                ).allowsHitTesting(false)
            }
            VStack(alignment: .leading, spacing: 0) {
                word(\.masthead, "Papped", .fig(112, .semibold)).tracking(-8).lineLimit(1).minimumScaleFactor(0.3).multilineTextAlignment(
                    .center
                ).foregroundStyle(issue.ink.color).frame(maxWidth: .infinity).frame(height: 108)
                HStack {
                    Text(issue.number > 0 ? "Issue \(issue.number)" : "Next issue"); Spacer();
                    if issue.shooters > 0 { Text(issue.shooters == 1 ? "Shot by one person" : "Shot by \(issue.shooters) people") }
                }.font(.fig(15)).foregroundStyle(topInk)
                word(\.line, prompts ? "A line under the title" : "", .fig(21)).foregroundStyle(topInk).padding(.top, 28).frame(
                    maxWidth: s.width * 0.72, alignment: .leading)
                if issue.layout == .high { head(tone).padding(.top, 20) }
            }.padding(.horizontal, 18).padding(.top, screen.top + 6 + drop)
            if issue.layout != .high {
                head(tone).padding(.horizontal, 20).padding(.bottom, edit == nil ? 128 : 178).frame(
                    maxWidth: .infinity, maxHeight: .infinity, alignment: issue.layout == .low ? .bottomLeading : .bottom)
            }
        }.frame(width: s.width, height: s.height).clipped()
    }
    private var topInk: Color {
        issue.layout == .high && issue.lightText ? .card : issue.isExample || !issue.lightText || issue.cover == nil ? .ink : .card
    }
    private func head(_ c: Color) -> some View {
        VStack(alignment: issue.layout == .centre ? .center : .leading, spacing: 12) {
            word(\.headline, prompts ? "Your headline" : "", .fig(56)).tracking(-2).lineSpacing(-8).multilineTextAlignment(
                issue.layout == .centre ? .center : .leading)
            if let by = issue.cover?.by, !by.isEmpty { Text("Cover by \(by)").font(.fig(17)) }
        }.foregroundStyle(issue.cover == nil ? .ink : c)
    }
    @ViewBuilder private func word(_ k: WritableKeyPath<Issue, String>, _ prompt: String, _ f: Font) -> some View {
        if let edit {
            TextField(
                "", text: edit[dynamicMember: k], prompt: Text(prompt.isEmpty ? "Write here" : prompt).foregroundStyle(.gray),
                axis: k == \.masthead ? .horizontal : .vertical
            ).font(f)
        } else if !issue[keyPath: k].isEmpty {
            Text(issue[keyPath: k]).font(f).fixedSize(horizontal: false, vertical: k != \.masthead)
        } else if !prompt.isEmpty {
            Text(prompt).font(f).opacity(0.55)
        }
    }
}
struct Parallax: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.visualEffect { v, g in
                v.offset(y: max(0, -g.frame(in: .scrollView).minY) * 0.35).scaleEffect(
                    1 + max(0, g.frame(in: .scrollView).minY) / 900, anchor: .bottom)
            }
        } else {
            content
        }
    }
}
/// A real cover, shrunk.
struct MiniCover: View {
    @Environment(\.screen) private var screen
    let issue: Issue
    let width: CGFloat
    var prompts = false
    var body: some View {
        let k = width / screen.size.width
        IssueCover(issue: issue, prompts: prompts).environment(\.still, true).scaleEffect(k, anchor: .topLeading).frame(
            width: width, height: screen.size.height * k, alignment: .topLeading
        ).clipped()
            .allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel(
                "\(issue.masthead), issue \(issue.number). \(issue.headline)")
    }
}

/// One story, laid out by its kind.
struct StoryView: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let story: Story
    var show: (Print) -> Void = { _ in }
    var sheet: () -> Void = {}
    var body: some View {
        let w = screen.size.width
        VStack(alignment: .leading, spacing: 0) {
            switch story.kind {
            case .photo:
                if let p = story.pics.first {
                    Button {
                        show(p.print())
                    } label: {
                        Photo(print: p.print()).frame(height: w * 1.32)
                    }.buttonStyle(.plain).burnIn()
                }
                words(44).padding(.vertical, 34)
            case .roll:
                words(
                    44, note: story.pics.count == 1 ? "One frame" : "See the contact sheet, \(story.pics.count) frames",
                    first: AnyView(RollStrip(pics: story.pics).padding(.vertical, 22))
                )
                .contentShape(Rectangle()).onTapGesture(perform: sheet).accessibilityAddTraits(.isButton).padding(.bottom, 54)
            case .prints:
                if !story.title.isEmpty {
                    Text(story.title).font(.fig(84)).tracking(-4.6).lineLimit(2).minimumScaleFactor(0.5).padding(.horizontal, 20).padding(
                        .top, 44
                    ).padding(.bottom, 22).floatIn()
                }
                if !story.text.isEmpty { Text(story.text).font(.fig(20)).padding(.horizontal, 22).padding(.bottom, 26).floatIn(0.1) }
                ForEach(Array(story.pics.enumerated()), id: \.offset) { i, p in
                    let pw = w * [0.8, 0.62, 0.88][i % 3], pr = p.print(i)
                    Button {
                        show(pr)
                    } label: {
                        PrintCard(print: pr, height: (pw - 20) * 1.25)
                    }.buttonStyle(.plain).zoomFrom(pr.id).frame(width: pw)
                        .rotationEffect(.degrees([-1.6, 1.8, -0.8][i % 3])).floatIn(
                            x: [-34, 34, 0][i % 3], y: 44, turn: [-3, 3, 1.5][i % 3]
                        )
                        .frame(maxWidth: .infinity, alignment: [.leading, .trailing, .center][i % 3]).padding(.horizontal, 20).padding(
                            .bottom, 50)
                }
            case .words: words(60).padding(.vertical, 76)
            }
        }.foregroundStyle(story.tone.text).frame(width: w, alignment: .leading).background(story.tone.color)
    }
    private func words(_ s: CGFloat, note: String = "", first: AnyView? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let first { first }
            if !story.title.isEmpty {
                Text(story.title).font(.fig(s)).tracking(-s * 0.034).lineSpacing(-s * 0.12).padding(.horizontal, 22).floatIn()
            }
            if !story.text.isEmpty {
                Text(story.text).font(.fig(story.title.isEmpty ? 25 : 20)).padding(.horizontal, 22).padding(
                    .top, story.title.isEmpty ? 0 : 14
                ).floatIn(0.12)
            }
            if !note.isEmpty { Text(note).font(.fig(17, .regular)).opacity(0.72).padding(.horizontal, 22).padding(.top, 6) }
        }
    }
}

/// A strip of negatives that unspools as you reach it, then keeps turning, slowly.
struct RollStrip: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    @Environment(\.accessibilityReduceMotion) private var calm
    let pics: [Pic]
    @State private var start: Date?
    @State private var seen = false
    private let cell: CGFloat = 189
    var body: some View {
        let w = screen.size.width, n = max(1, pics.count), copies = Int(ceil((w + 80) / (cell * CGFloat(n)))) + 1, loop = cell * CGFloat(n)
        let strip = HStack(spacing: 0) {
            ForEach(0..<(copies * n), id: \.self) { i in
                Photo(print: pics.isEmpty ? Print(id: "e") : pics[i % n].print(i)).frame(width: cell - 7, height: 156).padding(.trailing, 7)
            }
        }.padding(.vertical, 24).background(Color.film).overlay {
            VStack {
                Holes().padding(.top, 3); Spacer(); Holes().padding(.bottom, 3)
            }
        }.drawingGroup()
        TimelineView(.animation(minimumInterval: nil, paused: calm || still || !seen)) { t in
            let e = start.map { max(0, t.date.timeIntervalSince($0)) } ?? 0
            strip.offset(x: -(CGFloat(15 * e + 520 * (1 - exp(-e * 1.15)))).truncatingRemainder(dividingBy: loop) - 20)
        }
        .frame(width: w + 40, height: 204, alignment: .leading).clipped().rotationEffect(.degrees(1.6)).frame(width: w, height: 218).shadow(
            color: .black.opacity(0.28), radius: 9, y: 6
        )
        .onScrollVisibilityChange(threshold: 0.15) { v in
            seen = v; if v, start == nil { start = Date() }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("A roll of \(pics.count) photos")
    }
}

/// The latest issue, then everything around it: what just came in, the assignment, classifieds and the newsstand.
struct HomeScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var bar = false
    @State private var contents = false
    @State private var draft = ""
    @State private var answering: UUID?
    @State private var reply = ""
    @FocusState private var typing: String?

    var body: some View {
        let issue = store.stand.first
        ScrollViewReader { proxy in
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let issue { IssueCover(issue: issue).id("cover") } else { empty.id("cover") }
                        press.id("press")
                        if !store.events.isEmpty { WhatsOn().id("events") }
                        if let issue {
                            ForEach(issue.stories) { s in
                                StoryView(story: s, show: { router.go(.photo($0)) }, sheet: { router.go(.sheet(s.title, s.pics)) }).id(
                                    s.id.uuidString)
                            }
                        }
                        assignment.id("assignment"); vote.id("vote"); classifieds.id("ads"); stand.id("stand"); end
                    }.background(Color.paper)
                }
                .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).ignoresSafeArea(edges: .top).background(
                    Color.paper.ignoresSafeArea()
                )
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y
                } action: { old, y in
                    if y < 380 {
                        if bar { withAnimation(.settle) { bar = false } }
                    } else if y < old - 2, !bar {
                        withAnimation(.settle) { bar = true }
                    } else if y > old + 2, bar, !contents {
                        withAnimation(.settle) { bar = false }
                    }
                }
                .onChange(of: typing) { _, f in
                    if let f {
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(320));
                            withAnimation(.settle) { proxy.scrollTo(f, anchor: .init(x: 0.5, y: 0.35)) }
                        }
                    }
                }
                .task {
                    if Camera.isTest, let g = Camera.testScreen, g.hasPrefix("at-") || g.hasPrefix("ex-") {
                        try? await Task.sleep(for: .milliseconds(600)); let k = String(g.dropFirst(3));
                        if k == "contents" {
                            bar = true; contents = true
                        } else if let n = Int(k) {
                            proxy.scrollTo(issue?.stories[n].id.uuidString ?? "", anchor: .top); bar = true
                        } else {
                            proxy.scrollTo(k, anchor: .top)
                        }
                    }
                }
            } glass: {
                top(issue, proxy)
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: store.draft.cover?.key)
    }

    // MARK: Top bar and contents
    private func top(_ issue: Issue?, _ proxy: ScrollViewProxy) -> some View {
        ZStack(alignment: .top) {
            if contents {
                Color.black.opacity(0.42).ignoresSafeArea().onTapGesture { withAnimation(.settle) { contents = false } }.transition(
                    .opacity
                ).accessibilityLabel("Close contents").accessibilityAddTraits(.isButton)
                VStack(alignment: .leading, spacing: 0) {
                    Text(
                        issue.map {
                            $0.isExample
                                ? "Issue 14, an example"
                                : $0.ownerID.isEmpty ? "Your issue \($0.number)" : "\($0.owner)'s issue \($0.number)"
                        } ?? "Nothing yet"
                    ).font(.fig(17)).foregroundStyle(Color.soft).padding(.bottom, 4)
                    row("Cover", issue?.cover?.by.isEmpty == false ? "by \(issue!.cover!.by)" : "", "cover", 0, proxy)
                    ForEach(Array((issue?.stories ?? []).filter { !$0.title.isEmpty }.enumerated()), id: \.element.id) { i, s in
                        row(
                            s.title, s.kind == .roll ? "\(s.pics.count) frames" : s.kind == .prints ? "\(s.pics.count) of you lot" : "",
                            s.id.uuidString, i + 1, proxy)
                    }
                    if !store.events.isEmpty {
                        row("What's on", "\(store.events.filter { $0.state == .live }.count) now", "events", 5, proxy)
                    }
                    row(
                        "Assignment", Assignment.thisWeek().title.lowercased().replacingOccurrences(of: ".", with: ""), "assignment", 6,
                        proxy)
                    row("Next cover", store.draft.cover == nil ? "vote" : "circled", "vote", 6, proxy)
                    row(
                        "Classifieds",
                        {
                            let n = store.myAds.flatMap(\.replies).count; return n == 0 ? "ask" : n == 1 ? "1 reply" : "\(n) replies"
                        }(), "ads", 7, proxy)
                    row("Newsstand", "\(store.stand.count) out", "stand", 8, proxy)
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 70).padding(.bottom, 22)
                    .background {
                        Color.card.overlay { Paper() }.compositingGroup().ignoresSafeArea(edges: .top).shadow(
                            color: .black.opacity(0.35), radius: 18, y: 8)
                    }
                    .transition(.move(edge: .top))
            }
            HStack(spacing: 8) {
                Button {
                    withAnimation(.settle) {
                        contents = false; proxy.scrollTo("cover", anchor: .top)
                    }
                } label: {
                    Text("Papped").font(.fig(25, .semibold)).tracking(-1.2).foregroundStyle(Color.flashRed).padding(.horizontal, 6).frame(
                        minHeight: 34)
                }.buttonStyle(.glass)
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.settle) { contents.toggle() }
                        } label: {
                            Text(contents ? "Close" : "Contents").font(.fig(16)).frame(minHeight: 34).contentTransition(.opacity)
                        }
                        Button {
                            contents = false; router.home(.you)
                        } label: {
                            Text("Profile").font(.fig(16)).frame(minHeight: 34)
                        }
                    }.buttonStyle(.glass)
                }
            }.tint(.ink).padding(.horizontal, 14).padding(.top, 4).offset(y: bar ? 0 : -150).opacity(bar ? 1 : 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private func row(_ t: String, _ note: String, _ id: String, _ i: Int, _ p: ScrollViewProxy) -> some View {
        Button {
            withAnimation(.settle) { contents = false };
            withAnimation(.timingCurve(0.4, 0, 0.1, 1, duration: 1)) { p.scrollTo(id, anchor: .top) }
        } label: {
            VStack(spacing: 0) {
                HStack {
                    Text(t).font(.fig(28)).tracking(-0.6).lineLimit(1); Spacer();
                    Text(note).font(.pen(29)).foregroundStyle(Color.pencil).lineLimit(1)
                }.frame(height: 56)
                Rectangle().fill(Color.ink.opacity(0.3)).frame(height: 1)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).expose(0.12 + Double(i) * 0.04)
    }

    // MARK: Sections
    private var empty: some View {
        ZStack(alignment: .bottomLeading) {
            Color.envelope
            VStack(alignment: .leading, spacing: 16) {
                Text("Papped").font(.fig(112, .semibold)).tracking(-8).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Color.flashRed);
                Spacer()
                Text("Your first magazine is waiting to be made.").font(.fig(50)).tracking(-1.8).lineSpacing(-6)
                Button("Make it") { router.home(.make) }.buttonStyle(InkButton())
            }.foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, screen.top + 6).padding(.bottom, 128)
        }.frame(width: screen.size.width, height: screen.size.height)
    }
    private var press: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Stop press").font(.fig(27)); Spacer();
                Text("next issue \(Assignment.toPress(store.data.pressDay ?? 1))").font(.fig(16, .regular)).foregroundStyle(
                    Color.soft)
            }.floatIn()
            if let s = store.waiting.first {
                Envelope(shot: s, more: store.waiting.count - 1) { router.open(.darkroom([s])) }.padding(.top, 26)
            } else {
                Text("Nobody has papped you lately.").font(.pen(42)).padding(.top, 16).floatIn(0.1)
                Button {
                    router.open(.camera(nil))
                } label: {
                    Text("Get them first").font(.fig(17)).foregroundStyle(Color.paper).padding(.horizontal, 24).frame(minHeight: 48)
                        .background(Color.ink, in: Capsule())
                }.buttonStyle(.plain).padding(.top, 14).floatIn(0.2)
            }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 40).padding(.bottom, 56)
    }
    /// This week's brief. Blue, so it never looks like a story.
    private var assignment: some View {
        let a = Assignment.thisWeek()
        return VStack(alignment: .leading, spacing: 0) {
            Text("This week's assignment").font(.fig(17)).floatIn()
            Text(a.title).font(.fig(70)).tracking(-3.4).lineSpacing(-12).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                .floatIn(0.08)
            Text(a.brief).font(.pen(36)).lineSpacing(-2).padding(.top, 10).floatIn(0.16)
            Button {
                router.open(.camera(nil))
            } label: {
                Text("Take it").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 58).background(
                    Color.card, in: Capsule())
            }.buttonStyle(.plain).padding(.top, 28).floatIn(0.24)
        }.foregroundStyle(Color.card).padding(.horizontal, 22).padding(.vertical, 64).frame(width: screen.size.width, alignment: .leading)
            .background(Ink.blue.color)
    }
    private var candidates: [Pic] {
        let own = (store.printed + store.ofMe).prefix(8).map(store.pic); if !own.isEmpty { return own }
        return store.examples ? ["trees", "redcup", "hills"].compactMap { a in Issue.example.pics.first { $0.asset == a } } : []
    }
    @ViewBuilder private var vote: some View {
        let c = candidates, w = screen.size.width
        if !c.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Who gets the next cover?").font(.fig(46)).tracking(-1.5).padding(.horizontal, 22).floatIn()
                Text("Circle one. It goes on the front of your next issue.").font(.fig(18, .regular)).foregroundStyle(
                    Color.paper.opacity(0.75)
                ).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 28).floatIn(0.1)
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(c, id: \.key) { p in
                            let on = store.draft.cover?.key == p.key
                            Button {
                                store.draft.cover = on ? nil : p
                            } label: {
                                ZStack(alignment: .top) {
                                    Photo(print: p.print())
                                    Text(store.draft.masthead).font(.fig(78, .semibold)).tracking(-5.4).lineLimit(1).minimumScaleFactor(0.4)
                                        .foregroundStyle(on ? Color.flashRed : Color.envelope).padding(.horizontal, 8)
                                    GreaseRing(on: on, width: 7).padding(6)
                                }.frame(width: w * 0.7, height: w * 0.94)
                            }.buttonStyle(.plain).accessibilityLabel("Put \(p.caption) on the cover").accessibilityAddTraits(
                                on ? .isSelected : []
                            )
                            .scrollTransition(.interactive, axis: .horizontal) { v, t in
                                v.scaleEffect(1 - abs(t.value) * 0.09).brightness(-abs(t.value) * 0.32)
                            }
                        }
                    }.scrollTargetLayout()
                }.contentMargins(.horizontal, w * 0.15, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
                Text(store.draft.cover == nil ? "no pressure" : "noted. it's on the cover.").font(.pen(32)).foregroundStyle(Color.envelope)
                    .contentTransition(.opacity).animation(.easeInOut(duration: 0.4), value: store.draft.cover).padding(.horizontal, 22)
                    .padding(.top, 20)
            }.padding(.vertical, 70).frame(width: w).foregroundStyle(Color.paper).background(Color.film)
        }
    }
    private var classifieds: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Classifieds").font(.fig(62)).tracking(-3).floatIn()
                Text("Someone you know knows. Printed for your friends, nobody else.").font(.fig(18)).floatIn(0.08)
                VStack(alignment: .leading, spacing: 2) {
                    Text("What do you need to know?").font(.fig(15)).foregroundStyle(Color.soft)
                    TextField("", text: $draft, prompt: Text("Anyone moved to Pune alone?").foregroundStyle(Color.soft), axis: .vertical)
                        .font(.pen(33)).focused($typing, equals: "ad").lineLimit(1...3).frame(minHeight: 50)
                }.id("ad").padding(18).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 8, y: 5).rotationEffect(
                    .degrees(-0.9)
                ).floatIn(0.16, x: -30, y: 40, turn: -3)
                Button("Place the ad") {
                    let q = draft.trimmed; guard !q.isEmpty else { typing = "ad"; return }; withAnimation(.settle) { store.place(q) };
                    draft = ""; typing = nil
                }.buttonStyle(InkButton()).floatIn(0.24)
            }.padding(.horizontal, 22).padding(.vertical, 56).background(Color.envelope)
            VStack(alignment: .leading, spacing: 36) {
                ForEach(store.myAds) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(a.text).font(.fig(24)).tracking(-0.4)
                        if a.replies.isEmpty {
                            Text("Yours. It goes out with your next issue.").font(.fig(16, .regular)).foregroundStyle(Color.soft)
                        }
                        ForEach(a.replies) { r in Text("\u{201C}\(r.text)\u{201D} \(r.from)").font(.pen(32)).foregroundStyle(Color.pencil) }
                        Button("Take it down") { withAnimation(.settle) { store.takeDown(a) } }.font(.fig(15, .regular)).foregroundStyle(
                            Color.soft
                        ).frame(minHeight: 36)
                    }.floatIn(x: -24).transition(.opacity)
                }
                ForEach(store.asked, id: \.ad.id) { a, f in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(a.text).font(.fig(24)).tracking(-0.4); Text(f.name).font(.fig(16, .regular)).foregroundStyle(Color.soft)
                        if let r = store.data.answered?[a.id.uuidString] {
                            Text("You: \(r)").font(.pen(31)).foregroundStyle(Color.pencil);
                            if store.waitingFor(f.id).contains(where: { $0.ref == a.id }) {
                                Text("\(f.name) gets this when you're next together.").font(.fig(15, .regular)).foregroundStyle(Color.soft)
                            }
                        } else if answering == a.id {
                            TextField("Write it how you'd say it", text: $reply, axis: .vertical).font(.pen(31)).focused(
                                $typing, equals: a.id.uuidString
                            ).id(a.id.uuidString).padding(12).background(Color.card)
                            Button("Send it back") {
                                let r = reply.trimmed; if !r.isEmpty { withAnimation(.settle) { store.answer(a, f, r) } }; answering = nil;
                                reply = ""; typing = nil
                            }.buttonStyle(InkButton())
                        } else {
                            Button {
                                withAnimation(.settle) {
                                    answering = a.id; reply = ""
                                }; typing = a.id.uuidString
                            } label: {
                                Text("I can help").font(.fig(17)).foregroundStyle(Color.paper).padding(.horizontal, 24).frame(minHeight: 48)
                                    .background(Color.ink, in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }.floatIn(x: 24)
                }
                if store.examples {
                    Button {
                        router.go(.thread)
                    } label: {
                        HStack(spacing: 18) {
                            Photo(print: Issue.example.stories[3].pics[1].print()).frame(width: 92, height: 112).padding(6).padding(
                                .bottom, 10
                            ).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 6, y: 4).rotationEffect(.degrees(-2.5))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Has anyone switched from engineering to design?").font(.fig(22));
                                Text("Dev did. He's Aisha's cousin.").font(.pen(27)).foregroundStyle(Color.pencil);
                                Text("Example").font(.fig(14, .regular)).foregroundStyle(Color.soft)
                            }.multilineTextAlignment(.leading)
                        }
                    }.buttonStyle(.plain).floatIn(x: -30, y: 40, turn: -2)
                }
            }.padding(.horizontal, 22).padding(.vertical, store.myAds.isEmpty && store.asked.isEmpty && !store.examples ? 0 : 48)
        }.foregroundStyle(Color.ink)
    }
    @ViewBuilder private var stand: some View {
        if store.stand.count > 0 {
            VStack(alignment: .leading, spacing: 0) {
                Text("Newsstand").font(.fig(62)).tracking(-3).padding(.horizontal, 22).floatIn()
                Text(store.theirs.isEmpty ? "Your friends' issues turn up here when you meet." : "Everything that's out.").font(.fig(18))
                    .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 26).floatIn(0.1)
                Shelf(issues: store.stand)
            }.foregroundStyle(Color.card).padding(.vertical, 60).frame(width: screen.size.width, alignment: .leading).background(
                Tone.red.color)
        }
    }
    private var end: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("That's\nthe issue.").font(.fig(64)).tracking(-2.8).lineSpacing(-10).floatIn()
            let n = store.draft.pics.count
            Text(n == 0 ? "Your next one is empty. Go and catch someone." : "Your next one has \(n) \(n == 1 ? "photo" : "photos") so far.")
                .font(.fig(19, .regular)).foregroundStyle(Color.soft).floatIn(0.1)
            Button(n == 0 ? "Open the camera" : "Work on it") { n == 0 ? router.open(.camera(nil)) : router.home(.make) }.buttonStyle(
                InkButton()
            ).floatIn(0.2)
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 64)
    }
}

/// Covers in a row. The one in front is lit, the rest wait.
struct Shelf: View {
    @Environment(\.screen) private var screen
    @Environment(Router.self) private var router
    let issues: [Issue]
    var body: some View {
        let w = screen.size.width
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(issues) { i in
                    Button {
                        router.go(.read(i.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            MiniCover(issue: i, width: w * 0.56).shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                            Text(
                                i.isExample
                                    ? "Example issue" : i.ownerID.isEmpty ? "You, issue \(i.number)" : "\(i.owner), issue \(i.number)"
                            ).font(.fig(17))
                            if !i.isExample { Text("Papped by \(i.pappedBy)").font(.pen(27)) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).zoomFrom(i.id.uuidString)
                        .scrollTransition(.interactive, axis: .horizontal) { v, t in
                            v.scaleEffect(1 - abs(t.value) * 0.08).brightness(-abs(t.value) * 0.22)
                        }
                }
            }.scrollTargetLayout()
        }.contentMargins(.horizontal, 22, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
            .scrollClipDisabled()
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
    var body: some View {
        let w = screen.size.width - 44
        ZStack(alignment: .bottom) {
            // Undeveloped, so there is nothing to see yet.
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color(red: 0.2, green: 0.13, blue: 0.09), Color(red: 0.1, green: 0.06, blue: 0.045)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            }
            .padding([.horizontal, .top], 11).background(Color.card).frame(width: w * 0.6, height: 210).shadow(
                color: .black.opacity(0.25), radius: 6, y: 3
            )
            .rotationEffect(.degrees(up ? 3.5 : 0)).offset(y: up ? -172 : -40)
            VStack(spacing: 6) {
                Text("\(shot.by) papped you").font(.pen(56)).lineLimit(1).minimumScaleFactor(0.6)
                Text(shot.date.spoken).font(.pen(34))
                Button {
                    withAnimation(.easeIn(duration: 0.42)) { flood = true };
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) { open() };
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { flood = false }
                } label: {
                    Text("Develop it").font(.fig(18)).foregroundStyle(Color.paper).padding(.horizontal, 28).frame(minHeight: 52).background(
                        Color.ink, in: Capsule())
                }.buttonStyle(.plain).padding(.top, 10)
                if shot.example == true || more > 0 {
                    Text(more > 0 ? "and \(more) more in the tray" : "an example, to try the darkroom").font(.fig(14, .regular))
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
        .frame(width: w, height: 390, alignment: .bottom).rotationEffect(.degrees(-1.4)).floatIn(y: 46, turn: -1.5).zIndex(5)
        .onScrollVisibilityChange(threshold: 0.45) { v in
            guard v, !up else { return }
            withAnimation(calm ? nil : .timingCurve(0.16, 0.7, 0.1, 1, duration: 1.7).delay(0.45)) { up = true }
            if !calm { withAnimation(.easeInOut(duration: 1.5).delay(1)) { sweep = 1.4 } }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: up)
    }
}

/// One whole issue, cover to back page.
struct Reader: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: UUID
    @State private var file: URL?
    @State private var front: Image?
    @State private var reporting = false
    @State private var replacing = false
    @State private var deleting = false
    var body: some View {
        if let i = store.issue(id) {
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        IssueCover(issue: i, drop: 40)
                        ForEach(i.stories) { s in
                            StoryView(story: s, show: { router.go(.photo($0)) }, sheet: { router.go(.sheet(s.title, s.pics)) })
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("That's\nthe issue.").font(.fig(64)).tracking(-2.8).lineSpacing(-10)
                            Text(
                                i.isExample
                                    ? "An example, so you can see how one reads."
                                    : "Out \(i.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))."
                            ).font(.fig(19, .regular)).foregroundStyle(Color.soft)
                            if i.isExample { Button("Make one like it") { copy(i) }.buttonStyle(InkButton()).padding(.top, 12) }
                        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 64)
                    }.background(Color.paper)
                }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
            } glass: {
                EmptyView()
            }
            .toolbar {
                if let file {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if let front {
                                ShareLink(item: front, preview: SharePreview(i.masthead, image: front)) {
                                    Label("Just the cover", systemImage: "photo")
                                }
                            }
                            ShareLink(item: file) { Label("The whole issue, as a PDF", systemImage: "book.pages") }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }.accessibilityLabel("Send this issue")
                    }
                }
                if !i.isExample {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if i.ownerID.isEmpty {
                                Button("Edit it again", systemImage: "pencil") { store.draft.isBlank ? copy(i) : (replacing = true) }
                            } else {
                                Button("Report", systemImage: "flag") { reporting = true }
                            }; Button("Delete", systemImage: "trash", role: .destructive) { deleting = true }
                        } label: {
                            Image(systemName: "ellipsis")
                        }.accessibilityLabel("More")
                    }
                }
            }
            .confirmationDialog("This replaces the issue you're making now.", isPresented: $replacing, titleVisibility: .visible) {
                Button("Replace it", role: .destructive) { copy(i) }
            }
            .confirmationDialog("Delete this issue for good?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    router.back(); store.drop(i)
                }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(700)); front = Darkcloth.image(IssueCover(issue: i), store: store, screen: screen);
                file = Press.pdf(i, store: store, screen: screen)
            }
            .modifier(
                Reporting(on: $reporting, friend: store.friends.first { $0.id == i.ownerID }, about: i.owner, ref: i.id.uuidString) {
                    router.back(); store.drop(i)
                })
        }
    }
    private func copy(_ i: Issue) {
        if i.isExample, !store.draft.isBlank, !replacing { replacing = true; return }; router.back(); store.editAgain(i); router.home(.make)
    }
}

/// Prints an issue to a PDF that anyone can open.
enum Press {
    @MainActor static func pdf(_ i: Issue, store: Store, screen: Screen) -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "\(i.masthead.replacingOccurrences(of: "/", with: "-")) issue \(max(1, i.number)).pdf")
        let pages: [AnyView] = [AnyView(IssueCover(issue: i))] + i.stories.map { AnyView(StoryView(story: $0)) }
        let r = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: screen.size))
        try? r.writePDF(to: url) { c in
            for p in pages {
                autoreleasepool {
                    let v = ImageRenderer(
                        content: p.overlay { Paper() }.environment(store).environment(\.screen, screen).environment(\.still, true)
                            .environment(\.colorScheme, .light));
                    v.scale = 2; v.isOpaque = true
                    guard let u = v.uiImage, let d = u.jpegData(compressionQuality: 0.8), let j = UIImage(data: d) else { return }
                    let b = CGRect(origin: .zero, size: u.size); c.beginPage(withBounds: b, pageInfo: [:]); j.draw(in: b)
                }
            }
        }
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
