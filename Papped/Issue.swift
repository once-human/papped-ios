import SwiftUI

struct IssueScreen: View {
    @Environment(Store.self) private var store
    let size: CGSize
    let top: CGFloat
    /// 0 is folded under the camera, 1 is open.
    let open: CGFloat
    var close: () -> Void
    var show: (Print) -> Void
    var goSheet: () -> Void
    var goThread: () -> Void
    var goFile: () -> Void
    var goPeople: () -> Void
    var openPerson: (Person) -> Void
    var develop: (Shot) -> Void
    @State private var bar = false
    @State private var target: String?
    @State private var draft = ""
    @State private var answering: String?
    @State private var reply = ""
    @FocusState private var typing: String?
    @State private var pulled = false

    private var covers: [Print] { store.printed.prefix(6).map(store.print) + Sample.covers }

    var body: some View {
        ScrollViewReader { proxy in
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover.id("cover")
                        if let s = store.waiting.first { press(s) }
                        stand.id("people")
                        if !store.printed.isEmpty { next.id("next") }
                        dinner.id("dinner"); caught.id("caught"); most.id("most"); vote.id("vote"); classifieds.id("ads"); end
                    }
                }
                .scrollIndicators(.hidden).scrollDisabled(open < 1).scrollDismissesKeyboard(.interactively).contentMargins(.bottom, typing == nil ? 0 : 340, for: .scrollContent)
                .onChange(of: typing) { _, f in
                    guard let f else { return }
                    Task { @MainActor in try? await Task.sleep(for: .milliseconds(80)); withAnimation(.settle) { proxy.scrollTo(f, anchor: .init(x: 0.5, y: 0.3)) } }
                }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, y in
                    if y < 420 { if bar { withAnimation(.settle) { bar = false } } }
                    else if y < old - 2, !bar { withAnimation(.settle) { bar = true } }
                    else if y > old + 2, bar { withAnimation(.settle) { bar = false } }
                    if y < -95, !pulled, open == 1 { pulled = true; close() } else if y > -5 { pulled = false }
                }
                .background(Color.paper)
                .task { if Camera.isTest, let g = Camera.testScreen, g.hasPrefix("at-") { try? await Task.sleep(for: .milliseconds(700)); proxy.scrollTo(String(g.dropFirst(3)), anchor: .top); if g == "at-vote" { bar = true } } }
            } glass: {
                VStack {
                    HStack {
                        Button { withAnimation(.settle) { proxy.scrollTo("cover", anchor: .top) } } label: { Text("Papped").font(.fig(25, .semibold)).tracking(-1.2).foregroundStyle(Color.flashRed).padding(.horizontal, 6).frame(minHeight: 34) }
                        Spacer()
                        Menu {
                            jump("Cover", "cover", proxy); jump("People", "people", proxy)
                            if !store.printed.isEmpty { jump("Issue 15 so far", "next", proxy) }
                            jump("Saturday dinner", "dinner", proxy); jump("Caught", "caught", proxy); jump("Most papped", "most", proxy); jump("Next cover", "vote", proxy); jump("Classifieds", "ads", proxy)
                        } label: { Text("Contents").font(.fig(16)).frame(minHeight: 34) }
                    }
                    .buttonStyle(.glass).tint(.ink).padding(.horizontal, 14).padding(.top, top + 2)
                    .offset(y: bar ? 0 : -150).opacity(bar ? 1 : 0)
                    Spacer()
                    if typing == nil {
                        HStack(spacing: 22) {
                        Button(action: goPeople) { Text("People").font(.fig(17)).frame(width: 84, height: 50) }.buttonStyle(.plain).glassEffect(.regular.tint(Color.paper.opacity(0.82)).interactive(), in: .capsule)
                        Button(action: close) { Circle().fill(Color.flashRed).padding(8).frame(width: 70, height: 70) }
                            .buttonStyle(.plain).glassEffect(.clear.interactive(), in: .circle).accessibilityLabel("Back to the camera")
                        Button(action: goFile) { Text("You").font(.fig(17)).frame(width: 84, height: 50) }.buttonStyle(.plain).glassEffect(.regular.tint(Color.paper.opacity(0.82)).interactive(), in: .capsule)
                        }.foregroundStyle(Color.ink).padding(.bottom, 30).transition(.opacity)
                    }
                }.opacity(open).allowsHitTesting(open == 1)
            }
        }.sensoryFeedback(.selection, trigger: store.data.vote)
    }
    private func jump(_ t: String, _ id: String, _ p: ScrollViewProxy) -> some View { Button(t) { withAnimation(.timingCurve(0.4, 0, 0.1, 1, duration: 1)) { p.scrollTo(id, anchor: .top) } } }

    private var cover: some View {
        ZStack(alignment: .topLeading) {
            Photo(print: Print(id: "c", asset: "flowers", caption: "", back: "", by: "", focus: .init(x: 0.38, y: 0.5)))
                .visualEffect { v, g in v.offset(y: max(0, -g.frame(in: .scrollView).minY) * 0.35).scaleEffect(1 + max(0, g.frame(in: .scrollView).minY) / 900, anchor: .bottom) }
                .accessibilityLabel("Cover photo: someone hidden behind flowers and candles")
            LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.74), location: 0.86)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                Text("Papped").font(.fig(112, .semibold)).tracking(-8).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Color.flashRed).frame(maxWidth: .infinity).frame(height: 108)
                HStack { Text("Issue 14"); Spacer(); Text("Shot by 23 people") }.font(.fig(15)).foregroundStyle(Color.ink).opacity(open)
                Text("Kabir loses the bet.\nWe have the pictures.").font(.fig(21)).foregroundStyle(Color.ink).padding(.top, 34).opacity(open)
            }.padding(.horizontal, 18).padding(.top, -12 + (top + 4) * open)
            VStack(alignment: .leading, spacing: 12) {
                Text("Nobody did\nthe dishes.").font(.fig(56)).tracking(-2).lineSpacing(-8)
                Text("Cover by Meera").font(.fig(17))
            }.foregroundStyle(Color.card).padding(.horizontal, 20).padding(.bottom, 124).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }.frame(width: size.width, height: size.height).clipped()
    }

    private func press(_ s: Shot) -> some View {
        Button { develop(s) } label: {
            VStack(alignment: .leading, spacing: 6) { Text("\(s.by) papped you").font(.pen(56)); Text("Develop it in the darkroom").font(.fig(18)) }.foregroundStyle(Color.card).padding(.horizontal, 22).padding(.vertical, 44).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.8, green: 0.15, blue: 0.09))
        }.buttonStyle(.plain)
    }
    private var stand: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Everyone gets a magazine.").font(.fig(52)).tracking(-2).lineSpacing(-7).padding(.horizontal, 22)
            Text("Nobody gets to shoot their own.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 28)
            Newsstand(people: store.friends.map(store.person) + Sample.people, width: size.width, open: openPerson)
        }.foregroundStyle(Color.ink).padding(.top, 60).padding(.bottom, 70)
    }
    private var next: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Issue 15,\nso far").font(.fig(58)).tracking(-2.2).lineSpacing(-9).padding(.horizontal, 22).padding(.top, 60)
            Text("Your shots. Out on Sunday at eight.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22).padding(.vertical, 18)
            ForEach(Array(store.printed.enumerated()), id: \.element.id) { i, s in
                let w = size.width * [0.8, 0.62, 0.88][i % 3]
                Button { show(store.print(s)) } label: { PrintCard(print: store.print(s), height: (w - 20) * 1.2) }.buttonStyle(.plain)
                    .frame(width: w).frame(maxWidth: .infinity, alignment: [.leading, .trailing, .center][i % 3]).padding(.horizontal, 20).padding(.bottom, 44).burnIn()
            }
        }.foregroundStyle(Color.ink)
    }
    private var dinner: some View {
        VStack(alignment: .leading, spacing: 0) {
            Photo(print: Sample.dinner[0]).frame(height: size.width * 1.32).burnIn()
            Text("Four phones, one table, and a chicken that Riya still won't talk about.").font(.fig(25)).padding(.horizontal, 22).padding(.vertical, 30)
            Button(action: goSheet) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 4) {
                        Holes()
                        HStack(spacing: 6) { ForEach(Sample.dinner.dropFirst().prefix(3)) { Photo(print: $0).frame(height: 132) } }
                        Holes()
                    }.padding(.vertical, 4).background(Color.film)
                    Text("Saturday dinner").font(.fig(44)).tracking(-1.4).padding(.horizontal, 22).padding(.top, 24)
                    Text("See the contact sheet, nine frames").font(.fig(17, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22).padding(.top, 4)
                }
            }.buttonStyle(.plain).padding(.bottom, 80)
        }.foregroundStyle(Color.ink)
    }
    private var caught: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Caught").font(.fig(84)).tracking(-4.6).padding(.horizontal, 20).padding(.bottom, 26)
            ForEach(Array(Sample.caught.enumerated()), id: \.element.id) { i, p in
                let w = size.width * [0.8, 0.62, 0.9][i]
                Button { show(p) } label: { PrintCard(print: p, height: (w - 20) * 1.25) }.buttonStyle(.plain)
                    .frame(width: w).frame(maxWidth: .infinity, alignment: [.leading, .trailing, .center][i]).padding(.horizontal, 20).padding(.bottom, 52).burnIn()
            }
        }.foregroundStyle(Color.ink).padding(.bottom, 24)
    }
    private var most: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Most papped").font(.fig(66)).tracking(-3.4).padding(.bottom, 10)
            Text("Counted in people who caught them, not people who watched.").font(.fig(18)).padding(.bottom, 26)
            ForEach([("Kabir", 41), ("Meera", 33), ("Dev", 19)], id: \.0) { n, c in
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline) { Text(n).font(.pen(52)); Spacer(); Text("\(c)").font(.fig(64)).tracking(-3).monospacedDigit() }.frame(height: 84)
                    Rectangle().frame(height: 1.5)
                }.accessibilityElement(children: .combine).burnIn()
            }
            Text("Still at large").font(.fig(30)).padding(.top, 44)
            Text("Aisha. Papped by 2 people, ever.").font(.pen(36)).padding(.top, 4)
        }.foregroundStyle(Color.card).padding(.horizontal, 22).padding(.vertical, 64).frame(width: size.width, alignment: .leading).background(Color(red: 0.8, green: 0.15, blue: 0.09))
    }
    private var vote: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who gets the next cover?").font(.fig(46)).tracking(-1.5).padding(.horizontal, 22)
            Text("Circle one.").font(.fig(18, .regular)).foregroundStyle(Color.paper.opacity(0.75)).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 28)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(covers) { c in
                        let on = store.data.vote == c.id
                        Button { store.data.vote = on ? nil : c.id } label: {
                            ZStack(alignment: .top) {
                                Photo(print: c)
                                Text("Papped").font(.fig(78, .semibold)).tracking(-5.4).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(on ? Color.flashRed : Color.envelope).padding(.horizontal, 8)
                                GreaseRing(on: on, width: 7).padding(6)
                            }.frame(width: size.width * 0.7, height: size.width * 0.94)
                        }.buttonStyle(.plain).accessibilityLabel("Vote for \(c.caption)").accessibilityAddTraits(on ? .isSelected : [])
                            .scrollTransition(.interactive, axis: .horizontal) { v, p in v.scaleEffect(1 - abs(p.value) * 0.09).brightness(-abs(p.value) * 0.32) }
                    }
                }.scrollTargetLayout()
            }.contentMargins(.horizontal, size.width * 0.15, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
            Text(store.data.vote == nil ? "no pressure" : "noted. our lips are sealed.").font(.pen(32)).foregroundStyle(Color.envelope).contentTransition(.opacity).animation(.easeInOut(duration: 0.4), value: store.data.vote).padding(.horizontal, 22).padding(.top, 20)
        }.padding(.vertical, 70).frame(width: size.width).foregroundStyle(Color.paper).background(Color.film)
    }
    private var classifieds: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Classifieds").font(.fig(62)).tracking(-3)
                Text("Someone you know knows. For your friends and their friends, nobody else.").font(.fig(18))
                VStack(alignment: .leading, spacing: 2) {
                    Text("What do you need to know?").font(.fig(15)).foregroundStyle(Color.soft)
                    TextField("", text: $draft, prompt: Text("Anyone moved to Pune alone?").foregroundStyle(Color.soft), axis: .vertical).font(.pen(33)).focused($typing, equals: "ad").lineLimit(1...3).frame(minHeight: 50).id("ad")
                }.padding(18).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 8, y: 5)
                Button("Place the ad") { let q = draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !q.isEmpty else { return }; withAnimation(.settle) { store.data.ads.insert(q, at: 0) }; draft = ""; typing = nil }.buttonStyle(InkButton())
            }.padding(.horizontal, 22).padding(.vertical, 56).background(Color.envelope)
            VStack(alignment: .leading, spacing: 34) {
                ForEach(store.data.ads, id: \.self) { a in
                    VStack(alignment: .leading, spacing: 4) { Text(a).font(.pen(35)); Text("Yours. Saved for issue 15.").font(.fig(16, .regular)).foregroundStyle(Color.soft) }
                        .contextMenu { Button("Take it down", role: .destructive) { withAnimation(.settle) { store.data.ads.removeAll { $0 == a } } } }.transition(.opacity)
                }
                Button(action: goThread) {
                    HStack(spacing: 18) {
                        Photo(print: Sample.caught[1]).frame(width: 92, height: 112).padding(6).padding(.bottom, 10).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 6, y: 4)
                        VStack(alignment: .leading, spacing: 6) { Text("Has anyone switched from engineering to design?").font(.fig(22)); Text("Dev did. He's Aisha's cousin.").font(.pen(27)).foregroundStyle(Color.pencil) }.multilineTextAlignment(.leading)
                    }
                }.buttonStyle(.plain)
                ForEach([("A dentist who doesn't rush you?", "Tara, Meera's flatmate"), ("Can someone teach me to drive a manual?", "Kabir")], id: \.0) { q, from in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(q).font(.fig(22)); Text(from).font(.fig(16, .regular)).foregroundStyle(Color.soft)
                        if let r = store.data.replies[q] { Text(r).font(.pen(31)).foregroundStyle(Color.pencil) }
                        else if answering == q {
                            TextField("Write it how you'd say it", text: $reply, axis: .vertical).font(.pen(31)).focused($typing, equals: q).id(q).padding(12).background(Color.card)
                            Button("Send it back") { let r = reply.trimmingCharacters(in: .whitespacesAndNewlines); if !r.isEmpty { withAnimation(.settle) { store.data.replies[q] = r } }; answering = nil; reply = ""; typing = nil }.buttonStyle(InkButton())
                        } else { Button { withAnimation(.settle) { answering = q; reply = "" }; typing = q } label: { Text("I can help").font(.fig(17)).foregroundStyle(Color.paper).padding(.horizontal, 24).frame(minHeight: 48).background(Color.ink, in: Capsule()) }.buttonStyle(.plain) }
                    }
                }
            }.padding(.horizontal, 22).padding(.vertical, 44)
        }.foregroundStyle(Color.ink)
    }
    private var end: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("That's\nthe issue.").font(.fig(64)).tracking(-2.8).lineSpacing(-10)
            Text(store.printed.isEmpty ? "Issue 15 is empty. Go and catch someone." : "Issue 15 has \(store.printed.count) of your photos so far.").font(.fig(19, .regular)).foregroundStyle(Color.soft)
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 170)
    }
}
