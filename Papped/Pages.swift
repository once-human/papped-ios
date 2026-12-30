import SwiftUI

struct Bar<Trailing: View>: View {
    let top: CGFloat
    let back: () -> Void
    @ViewBuilder var trailing: Trailing
    var body: some View {
        VStack {
            HStack {
                Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 26, height: 32) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Back")
                Spacer(); trailing
            }.tint(.ink).padding(.horizontal, 14).padding(.top, top + 2)
            Spacer()
        }
    }
}

struct DinnerSheet: View {
    @Environment(Store.self) private var store
    let width: CGFloat
    let top: CGFloat
    var back: () -> Void
    var show: (Print) -> Void
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Saturday dinner").font(.fig(44)).tracking(-1.4).padding(.top, top + 62).padding(.horizontal, 20).expose()
                    Text("drag the loupe, tap a frame").font(.pen(30)).foregroundStyle(Color.pencil).padding(.horizontal, 20).padding(.vertical, 12).expose(0.15)
                    ContactSheet(prints: Sample.dinner, width: width, circled: store.data.circled.union(["dinner1"])) { show($0) }.expose(0.1)
                    Text("One evening, four phones. Only the people at the table can see it.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(22).padding(.bottom, 50)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).background(Color.paper)
        } glass: { Bar(top: top, back: back) { EmptyView() } }
    }
}

struct PhotoScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.displayScale) private var scale
    let print: Print
    let size: CGSize
    let top: CGFloat
    var back: () -> Void
    @State private var flipped = false
    @State private var tilt = CGSize.zero
    @State private var share: Image?
    @State private var asking = false

    var body: some View {
        let w = size.width - 52, h = w * 1.2725
        Page {
            ZStack {
                Color.paper
                ZStack {
                    PrintCard(print: print, height: h, pen: 36).overlay {
                        LinearGradient(colors: [.clear, .white.opacity(0.32), .clear], startPoint: .init(x: -0.4 + tilt.width / 220, y: 0), endPoint: .init(x: 0.7 + tilt.width / 220, y: 1)).opacity(min(1, abs(tilt.width) / 60)).allowsHitTesting(false)
                    }.opacity(flipped ? 0 : 1)
                    VStack(alignment: .leading, spacing: 26) { Text(print.back).font(.pen(46)); Text(print.by).font(.pen(36)).foregroundStyle(Color.pencil); Spacer() }
                        .padding(30).frame(maxWidth: .infinity, alignment: .leading).frame(height: h + 73).background(Color(red: 0.925, green: 0.898, blue: 0.839)).shadow(color: .ink.opacity(0.25), radius: 12, y: 8)
                        .rotation3DEffect(.degrees(180), axis: (0, 1, 0)).opacity(flipped ? 1 : 0)
                }
                .frame(width: w).rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (0, 1, 0), perspective: 0.45)
                .rotation3DEffect(.degrees(tilt.width / 14), axis: (0, 1, 0), perspective: 0.5).rotation3DEffect(.degrees(-tilt.height / 18), axis: (1, 0, 0), perspective: 0.5)
                .gesture(DragGesture().onChanged { tilt = CGSize(width: max(-150, min(150, $0.translation.width)), height: max(-150, min(150, $0.translation.height))) }.onEnded { _ in withAnimation(.settle) { tilt = .zero } })
                .onTapGesture { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.8)) { flipped.toggle() } }
                .foregroundStyle(Color.ink).accessibilityAction(named: "Turn it over") { flipped.toggle() }
            }
        } glass: {
            ZStack(alignment: .bottom) {
                Bar(top: top, back: back) {
                    if print.shot != nil { Button { asking = true } label: { Image(systemName: "trash").frame(width: 26, height: 32) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Delete this photo") }
                }
                if let s = print.shot, let share {
                    ShareLink(item: share, preview: SharePreview(print.caption, image: share)) { Text(s.ofMe ? "Send it" : "Send it to \(s.who)").font(.fig(18)).foregroundStyle(Color.paper).padding(.horizontal, 22).frame(minHeight: 46) }
                        .buttonStyle(.glassProminent).tint(.ink).padding(.bottom, 40).transition(.opacity)
                }
            }
        }
        .confirmationDialog("Delete this photo for good?", isPresented: $asking, titleVisibility: .visible) { Button("Delete", role: .destructive) { if let s = print.shot { back(); store.remove(s) } } }
        .task {
            guard print.shot != nil else { return }
            try? await Task.sleep(for: .milliseconds(450))
            let r = ImageRenderer(content: PrintCard(print: print, height: 445, pen: 34).frame(width: 370).padding(26).background(Color.paper).overlay { Paper() }.environment(store)); r.scale = 3
            if let i = r.uiImage { withAnimation(.easeInOut) { share = Image(uiImage: i) } }
        }
    }
}

struct Thread: View {
    var back: () -> Void
    let top: CGFloat
    @State private var string: CGFloat = 0
    @State private var thanked = false
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    Text("Has anyone switched from engineering to design?").font(.fig(34)).tracking(-0.8).padding(.top, top + 62).expose()
                    HStack(alignment: .top, spacing: 10) {
                        person("riyasun", "You", "asked", 0); person("hands", "Aisha", "your friend", 18); person("walk", "Dev", "Aisha's cousin", 0)
                    }.overlay(alignment: .top) {
                        GeometryReader { g in
                            Path { p in let w = g.size.width; p.move(to: .init(x: w * 0.16, y: 10)); p.addQuadCurve(to: .init(x: w * 0.5, y: 28), control: .init(x: w * 0.33, y: 62)); p.addQuadCurve(to: .init(x: w * 0.84, y: 10), control: .init(x: w * 0.67, y: 54)) }
                                .trim(from: 0, to: string).stroke(Color.flashRed, style: .init(lineWidth: 2.5, lineCap: .round))
                        }
                    }.expose(0.15)
                    Text("\u{201C}I did it at 26. The scary part was the first six months. Call me, I'll tell you what I'd skip.\u{201D}").font(.pen(39)).lineSpacing(-3).expose(0.5)
                    Button(thanked ? "Dev knows" : "This helped me") { withAnimation(.settle) { thanked = true } }.buttonStyle(InkButton()).disabled(thanked).sensoryFeedback(.success, trigger: thanked)
                }.padding(.horizontal, 22).padding(.bottom, 60).foregroundStyle(Color.ink)
            }.background(Color.paper)
        } glass: { Bar(top: top, back: back) { EmptyView() } }
        .onAppear { withAnimation(.easeInOut(duration: 1.5).delay(0.7)) { string = 1 } }
    }
    private func person(_ a: String, _ n: String, _ r: String, _ y: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Photo(print: Print(id: a, asset: a, caption: "", back: "", by: "", focus: .init(x: 0.6, y: 0.6))).frame(height: 122)
            Text(n).font(.pen(28)).padding(.top, 6); Text(r).font(.fig(13, .regular)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.8)
        }.padding(7).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 7, y: 5).padding(.top, y).accessibilityElement(children: .combine)
    }
}

/// Your magazine. Other people shoot it; all you get to do is turn up.
struct FileScreen: View {
    @Environment(Store.self) private var store
    let size: CGSize
    let top: CGFloat
    var back: () -> Void
    var show: (Print) -> Void
    var getCaught: (String) -> Void
    var reset: () -> Void
    @State private var tab = 0
    @State private var asking = false
    @State private var someone = false
    @State private var naming = false
    @State private var text = ""

    var body: some View {
        let mine = (tab == 0 ? store.ofMe : store.sheet.reversed()).map(store.print)
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MagazineCover(title: store.data.name, photo: store.ofMe.first.map(store.print), line: store.ofMe.first.map { "Caught, by \($0.by)." } ?? "Nobody has the pictures. Yet.", sub: store.ofMe.first?.date.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? "This is your magazine. Someone else has to shoot it.", size: size, top: top)
                    HStack(alignment: .top, spacing: 0) {
                        BigNumber(n: store.pappedBy, title: "Papped by", sub: store.pappedBy == 1 ? "person has caught you" : "people have caught you")
                        BigNumber(n: store.caught, title: "Caught", sub: store.caught == 1 ? "person, by you" : "people, by you")
                    }.padding(.horizontal, 22).padding(.vertical, 48)
                    if !hunted.isEmpty { lookout }
                    Picker("Photos", selection: $tab.animation(.easeInOut(duration: 0.35))) { Text("Of you").tag(0); Text("By you").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 22).padding(.top, 44).padding(.bottom, 28)
                    if mine.isEmpty { Text(tab == 0 ? "Nobody has caught you yet." : "You haven't caught anyone yet.").font(.fig(24)).padding(.horizontal, 22).padding(.bottom, 24) }
                    LazyVGrid(columns: [.init(spacing: 16), .init()], spacing: 24) {
                        ForEach(mine) { p in Button { show(p) } label: { PrintCard(print: p, height: 176, pen: 26) }.buttonStyle(.plain).transition(.opacity) }
                    }.padding(.horizontal, 20)
                    Button("Change your name") { text = store.data.name; naming = true }.font(.fig(16, .regular)).foregroundStyle(Color.soft).frame(maxWidth: .infinity, minHeight: 50).padding(.top, 30)
                    Button("Start over") { asking = true }.font(.fig(16, .regular)).foregroundStyle(Color.soft).frame(maxWidth: .infinity, minHeight: 50).padding(.bottom, 130)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).background(Color.paper)
        } glass: {
            ZStack(alignment: .bottom) {
                Bar(top: top, back: back) { EmptyView() }
                Menu { ForEach(store.names, id: \.self) { n in Button(n) { getCaught(n) } }; Button("Someone else") { someone = true } } label: { Text("Let someone catch you").font(.fig(18)).foregroundStyle(Color.paper).padding(.horizontal, 22).frame(minHeight: 46) }.buttonStyle(.glassProminent).tint(.ink).padding(.bottom, 40)
            }
        }
        .alert("Who's holding the phone?", isPresented: $someone) { TextField("Their name", text: $text); Button("They're ready") { let n = text.trimmed; text = ""; if !n.isEmpty { if !store.names.contains(n) { store.data.crew.append(n) }; getCaught(n) } }; Button("Cancel", role: .cancel) { text = "" } }
        .alert("Your name", isPresented: $naming) { TextField("Name", text: $text); Button("Save") { if !text.trimmed.isEmpty { store.data.name = text.trimmed }; text = "" }; Button("Cancel", role: .cancel) { text = "" } }
        .confirmationDialog("This deletes every photo in Papped from this iPhone.", isPresented: $asking, titleVisibility: .visible) { Button("Delete everything", role: .destructive, action: reset) }
    }
    private var hunted: [String] { store.lookouts + store.names.filter { !store.lookouts.contains($0) } }
    private var lookout: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("On the lookout").font(.fig(50)).tracking(-2)
            Text("The people you want to catch.").font(.fig(18)).padding(.top, 6).padding(.bottom, 18)
            ForEach(hunted, id: \.self) { n in
                let t = store.times(n)
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(n).font(.pen(46)).overlay { Rectangle().fill(Color.pencil).frame(height: 3).rotationEffect(.degrees(-3)).scaleEffect(x: t > 0 ? 1.08 : 0) }
                        Spacer(); Text(t == 0 ? "still at large" : t == 1 ? "caught once" : "caught \(t) times").font(.fig(17))
                    }.frame(height: 68)
                    Rectangle().frame(height: 1)
                }.accessibilityElement(children: .combine)
            }
        }.padding(.horizontal, 22).padding(.vertical, 48).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope)
    }
}
