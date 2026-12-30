import SwiftUI

extension Date {
    /// "21.40"
    var clock: String { Self.wall.string(from: self) }
    private static let wall: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH.mm"; return f
    }()
}
extension Event {
    var when: String {
        switch state {
        case .live: "On now"
        case .soon:
            Calendar.current.isDateInTomorrow(start)
                ? "Tomorrow, \(start.clock)" : start.formatted(.dateTime.weekday(.wide)) + ", \(start.clock)"
        case .over: Calendar.current.isDateInYesterday(start) ? "Last night" : start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
    }
}

// MARK: Tickets

/// A ticket with a bite out of each side, where the stub tears off.
struct TicketShape: Shape {
    var tear: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path(); p.addRect(r)
        for y in [r.minY, r.maxY] { p = p.subtracting(Path(ellipseIn: CGRect(x: tear - 11, y: y - 11, width: 22, height: 22))) }
        return p
    }
}

struct Ticket: View {
    let event: Event
    let width: CGFloat
    var body: some View {
        let tear = width * 0.71, ink = event.tone.text
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    if event.state == .live { Pulse() }
                    Text(event.when).font(.fig(15))
                }
                Spacer(minLength: 8)
                Text(event.title).font(.fig(40)).tracking(-1.8).lineSpacing(-7).lineLimit(2).minimumScaleFactor(0.7)
                Text(event.place).font(.fig(15, .regular)).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 5)
            }.padding(18).frame(width: tear, alignment: .leading)
            ZStack(alignment: .bottomLeading) {
                Photo(print: event.cover.print())
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                Text(event.state == .soon ? "soon" : "look in").font(.pen(27)).foregroundStyle(Color.card).padding(10)
            }.frame(width: width - tear)
        }
        .frame(width: width, height: 190).foregroundStyle(ink).background(event.tone.color)
        .overlay(alignment: .leading) {
            Path { p in
                p.move(to: .init(x: 0, y: 16)); p.addLine(to: .init(x: 0, y: 174))
            }.stroke(ink.opacity(0.75), style: .init(lineWidth: 2, lineCap: .round, dash: [1, 7])).offset(x: tear)
        }
        .clipShape(TicketShape(tear: tear)).contentShape(Rectangle())
        .compositingGroup().shadow(color: .ink.opacity(0.28), radius: 9, y: 6)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(event.title), \(event.place), \(event.when)")
    }
}
/// The recording light.
struct Pulse: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.still) private var still
    @State private var on = false
    var body: some View {
        Circle().fill(Color.card).frame(width: 9, height: 9).opacity(on ? 0.3 : 1)
            .onAppear { if !calm, !still { withAnimation(.easeInOut(duration: 1.1).repeatForever()) { on = true } } }.accessibilityHidden(
                true)
    }
}

/// The few things on right now. If nothing is, this isn't on the page.
struct WhatsOn: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What's on").font(.fig(46)).tracking(-1.8).padding(.horizontal, 22).floatIn()
            Text("Look in on a night while it happens.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22)
                .padding(.top, 4).floatIn(0.08)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(store.events) { e in
                        Button {
                            router.go(.event(e.id))
                        } label: {
                            Ticket(event: e, width: screen.size.width * 0.84)
                        }.buttonStyle(.plain).zoomFrom("event-" + e.id)
                    }
                }.scrollTargetLayout().padding(.vertical, 24)
            }.contentMargins(.horizontal, 22, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
                .scrollClipDisabled()
        }.foregroundStyle(Color.ink).padding(.top, 34).padding(.bottom, 34)
    }
}

// MARK: The night

/// A night in the order it happened. Drag the strip at the bottom to move through it.
struct EventScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: String
    @State private var at: String?
    @State private var scrubbing = false

    var body: some View {
        if let e = store.event(id) {
            let now = e.frames.first { $0.id == at }
            Page {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        cover(e).id("cover")
                        ForEach(Array(e.frames.enumerated()), id: \.element.id) { i, f in
                            VStack(alignment: .leading, spacing: 0) {
                                if let c = f.chapter {
                                    Text(c).font(.fig(58)).tracking(-2.7).lineSpacing(-10).fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 20).padding(.top, 58).padding(.bottom, 24).floatIn()
                                }
                                shown(f, i)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        end(e).id("end")
                    }.scrollTargetLayout().foregroundStyle(Color.card)
                }
                .scrollPosition(id: $at, anchor: .center).scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(
                    Color.film.ignoresSafeArea())
            } glass: {
                VStack(spacing: 10) {
                    Text(now?.at.clock ?? " ").font(.fig(scrubbing ? 40 : 21)).tracking(scrubbing ? -1.6 : -0.4).monospacedDigit()
                        .contentTransition(.numericText()).foregroundStyle(.white)
                        .padding(.horizontal, scrubbing ? 24 : 16).frame(height: scrubbing ? 66 : 44).glassEffect(.clear, in: .capsule)
                        .opacity(now == nil ? 0 : 1).padding(.top, -48).accessibilityHidden(now == nil)
                    Spacer()
                    if !e.frames.isEmpty { Strip(event: e, at: $at, scrubbing: $scrubbing) }
                    if e.state != .soon {
                        Button {
                            router.adding = true
                        } label: {
                            Text(e.state == .live ? "Add yours" : "I was there").font(.fig(18)).foregroundStyle(Color.card).frame(
                                maxWidth: .infinity, minHeight: 42)
                        }.buttonStyle(.glassProminent).tint(.flashRed)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 6).environment(\.colorScheme, .dark).animation(.settle, value: now?.id)
                    .animation(.settle, value: scrubbing)
            }
            .toolbarVisibility(.hidden, for: .tabBar).toolbarColorScheme(.dark, for: .navigationBar)
            .sheet(isPresented: Binding(get: { router.adding }, set: { router.adding = $0 })) {
                AddYours(id: id).environment(\.screen, screen)
            }
            .task {
                guard Camera.isTest, let g = Camera.testScreen else { return }
                try? await Task.sleep(for: .milliseconds(700))
                if g == "event2" {
                    at = "fred-58"
                } else if g == "event3" {
                    at = "fred-90"; scrubbing = true
                } else if g == "eventadd" {
                    router.adding = true
                } else if g == "eventend" {
                    at = "end"
                }
            }
        }
    }

    private func cover(_ e: Event) -> some View {
        ZStack(alignment: .bottomLeading) {
            Photo(print: e.cover.print()).modifier(Parallax(on: true))
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.35), .init(color: .film, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if e.state == .live { Pulse() }; Text(e.when)
                }.font(.fig(18))
                Text(e.title).font(.fig(84)).tracking(-4.6).lineSpacing(-16).lineLimit(2).minimumScaleFactor(0.6)
                Text(e.place).font(.fig(19))
                Text(
                    e.state == .soon
                        ? "Nobody's there yet. Come back when it starts."
                        : "Shot by \(e.shooters) people\(e.state == .live ? " so far" : "")."
                ).font(.pen(35)).foregroundStyle(Color.envelope)
            }.padding(.horizontal, 20).padding(.bottom, e.frames.isEmpty ? 40 : 185).expose(0.2)
        }.frame(width: screen.size.width, height: screen.size.height).clipped()
    }

    /// Big, right, left, and round again, so no two in a row sit the same way.
    private func shown(_ f: Frame, _ i: Int) -> some View {
        let w = screen.size.width, k = i % 3, fw = [w, w * 0.72, w * 0.6][k], h = [w * 1.12, w * 0.9, w * 0.78][k]
        return Button {
            router.go(.frame(id, f.id))
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Photo(print: f.pic.print()).frame(width: fw, height: h)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(f.at.clock).font(.fig(16)).monospacedDigit().foregroundStyle(Color(red: 0.95, green: 0.64, blue: 0.3))
                    Text(f.shot == nil ? f.by : "you").font(.pen(29)).lineLimit(1)
                }.padding(.horizontal, k == 0 ? 20 : 2)
            }.frame(width: fw, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).zoomFrom(f.id).accessibilityLabel("Photo by \(f.shot == nil ? f.by : "you"), \(f.at.clock)")
            .frame(maxWidth: .infinity, alignment: [.center, .trailing, .leading][k]).padding(.horizontal, k == 0 ? 0 : 20).padding(
                .bottom, 34
            ).burnIn()
    }

    @ViewBuilder private func end(_ e: Event) -> some View {
        if !e.frames.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                WhoWasThere(event: e).padding(.horizontal, -20).padding(.bottom, 50)
                Text(e.state == .live ? "Still going." : "That was\nthe night.").font(.fig(58)).tracking(-2.7).lineSpacing(-10).floatIn()
                Text(
                    e.state == .live
                        ? "New photos land here until \(e.end.clock)."
                        : "It's closed to new people. If you took photos there, you can still add them."
                ).font(.fig(19, .regular)).opacity(0.8).floatIn(0.1)
                Text("An example night, with made-up names. Your photos show up on your iPhone only, and nobody checks where you are yet.")
                    .font(.fig(15, .regular)).opacity(0.6).padding(.top, 10)
            }.padding(.horizontal, 20).padding(.top, 60).padding(.bottom, 210)
        }
    }
}

/// The night as a strip: tall where everyone was shooting, flat where nobody was.
struct Strip: View {
    let event: Event
    @Binding var at: String?
    @Binding var scrubbing: Bool
    private let bars = 44
    var body: some View {
        let first = event.frames.first!.at, last = event.frames.last!.at, span = max(60, last.timeIntervalSince(first))
        let places = event.frames.map { $0.at.timeIntervalSince(first) / span }
        let here = event.frames.firstIndex { $0.id == at }.map { places[$0] }
        GeometryReader { g in
            HStack(spacing: 0) {
                ForEach(0..<bars, id: \.self) { i in
                    let x = Double(i) / Double(bars - 1)
                    let busy = min(1, places.reduce(0) { $0 + exp(-pow(($1 - x) / 0.028, 2)) } / 2.2)
                    let near = here.map { abs($0 - x) < 0.6 / Double(bars) } ?? false
                    Capsule().fill(near ? Color.flashRed : .white.opacity(here.map { x <= $0 } ?? false ? 0.95 : 0.45)).frame(
                        width: near ? 4.5 : 3, height: 5 + 29 * busy + (near ? 7 : 0)
                    ).frame(maxWidth: .infinity)
                }
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { v in
                        let x = min(1, max(0, v.location.x / g.size.width)); scrubbing = true
                        guard let k = places.indices.min(by: { abs(places[$0] - x) < abs(places[$1] - x) }), event.frames[k].id != at else {
                            return
                        }
                        withAnimation(.easeOut(duration: 0.35)) { at = event.frames[k].id }
                    }.onEnded { _ in scrubbing = false })
        }
        .padding(.horizontal, 16).frame(height: 56).glassEffect(.regular, in: .capsule).sensoryFeedback(.selection, trigger: at) { _, _ in
            scrubbing
        }
        .accessibilityElement().accessibilityLabel("The night, by time").accessibilityValue(
            event.frames.first { $0.id == at }?.at.clock ?? "Start"
        )
        .accessibilityAdjustableAction { d in
            let k = event.frames.firstIndex { $0.id == at } ?? -1, n = d == .increment ? k + 1 : k - 1
            if event.frames.indices.contains(n) { at = event.frames[n].id }
        }
    }
}

// MARK: One photo

struct FrameScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let event: String
    let id: String
    @State private var reporting = false
    @State private var removing = false
    var body: some View {
        if let e = store.event(event), let f = e.frames.first(where: { $0.id == id }) {
            Page {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: screen.top + 56)
                    Photo(print: f.pic.print()).frame(width: screen.size.width, height: screen.size.width * 1.2725)
                    HStack(alignment: .firstTextBaseline) {
                        Text(f.at.clock).font(.fig(62)).tracking(-3).monospacedDigit(); Spacer();
                        if f.shot == nil {
                            Button {
                                router.go(.person(f.by))
                            } label: {
                                HStack(spacing: 10) {
                                    FaceStamp(.name(f.by), size: 40); Text("by \(f.by)").font(.pen(40)).lineLimit(1).underline()
                                }
                            }.buttonStyle(.plain).accessibilityHint("See what else they shot")
                        } else {
                            Text("by you").font(.pen(40))
                        }
                    }.padding(.horizontal, 20).padding(.top, 14)
                    Text("\(e.title), \(e.place)").font(.fig(16, .regular)).opacity(0.75).padding(.horizontal, 20)
                    Spacer(minLength: 0)
                }.foregroundStyle(Color.card).frame(width: screen.size.width, height: screen.size.height).background(Color.film).physical()
            } glass: {
                EmptyView()
            }
            .toolbarVisibility(.hidden, for: .tabBar).toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let s = f.shot {
                            Button("Take it off the night", systemImage: "minus.circle", role: .destructive) {
                                router.back(); store.unpost(s, from: event)
                            }
                        } else {
                            Button("That's me, remove it", systemImage: "person.crop.circle.badge.xmark") { removing = true };
                            Button("Report", systemImage: "flag") { reporting = true }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }.accessibilityLabel("More")
                }
            }
            .confirmationDialog("Take this photo down?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove it", role: .destructive) { gone(f) }
            } message: {
                Text("You don't need a reason. It goes straight away, and \(f.by) isn't told who asked.")
            }
            .modifier(Reporting(on: $reporting, friend: nil, about: f.by, ref: f.id) { gone(f) })
        }
    }
    private func gone(_ f: Frame) { router.back(); withAnimation(.settle) { store.hide(f.id) } }
}

// MARK: People you meet through a night

/// Everyone who shot it. The way to find people is to have been in the same place.
struct WhoWasThere: View {
    @Environment(Router.self) private var router
    let event: Event
    var body: some View {
        let by = Dictionary(grouping: event.frames.filter { $0.shot == nil }, by: \.by).sorted {
            ($1.value.count, $0.key) < ($0.value.count, $1.key)
        }
        VStack(alignment: .leading, spacing: 18) {
            Text("Who was there").font(.fig(34)).tracking(-0.9).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(by, id: \.key) { n, f in
                        Button {
                            router.go(.person(n))
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Photo(print: f[0].pic.print()).frame(width: 118, height: 146)
                                Text(n).font(.pen(32)).lineLimit(1)
                                Text(f.count == 1 ? "1 photo" : "\(f.count) photos").font(.fig(14, .regular)).opacity(0.7)
                            }.frame(width: 118, alignment: .leading)
                        }.buttonStyle(.plain).accessibilityElement(children: .combine)
                    }
                }
            }.contentMargins(.horizontal, 20, for: .scrollContent).scrollIndicators(.hidden)
        }.floatIn()
    }
}

/// Somebody you don't know yet, seen only through what they shot. No follower count, and no photo of them until you've met.
struct PersonScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let name: String
    var body: some View {
        let shot = store.events.map { e in (e, e.frames.filter { $0.by == name && $0.shot == nil }) }.filter { !$0.1.isEmpty }
        let on = store.lookouts.contains(name)
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(.fig(96, .semibold)).tracking(-5.6).lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(Color.flashRed)
                    Text("You haven't met. This is what they saw.").font(.fig(20)).padding(.top, 4)
                    Button(on ? "On your lookout" : "I want to catch them") { withAnimation(.settle) { store.look(name, !on) } }
                        .buttonStyle(
                            InkButton()
                        ).padding(.top, 24)
                    Text(
                        on
                            ? "They're in Friends, under On the lookout."
                            : "Nobody is added without saying yes."
                    )
                    .font(.fig(16, .regular)).foregroundStyle(Color.soft).padding(.top, 10)
                    ForEach(shot, id: \.0.id) { e, frames in
                        Button {
                            router.go(.event(e.id))
                        } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(e.title).font(.fig(32)).tracking(-0.8); Spacer();
                                Text(e.when).font(.fig(15, .regular)).foregroundStyle(Color.soft)
                            }
                        }.buttonStyle(.plain).padding(.top, 48).padding(.bottom, 18)
                        ForEach(Array(frames.enumerated()), id: \.element.id) { i, f in
                            Button {
                                router.go(.frame(e.id, f.id))
                            } label: {
                                PrintCard(
                                    print: Print(
                                        id: f.id, asset: f.pic.asset, file: f.pic.file, caption: f.at.clock,
                                        focus: .init(x: f.pic.x, y: f.pic.y)), height: 330)
                            }.buttonStyle(.plain).rotationEffect(.degrees(i % 2 == 0 ? -1.2 : 1.3)).floatIn().padding(.bottom, 30)
                        }
                    }
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, screen.top + 58).padding(.bottom, 110)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
    }
}

// MARK: Adding yours

struct AddYours: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let id: String
    var body: some View {
        if let e = store.event(id) {
            let shots = store.shots(at: id), rolls = shots.filter { $0.stage == .roll }, ready = shots.filter { $0.stage != .roll },
                left = Event.limit - store.posts(at: id).count
            ZStack {
                Color.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(e.state == .live ? "Add yours." : "Were you there?").font(.fig(50)).tracking(-2.2).padding(.top, 34)
                        Text(
                            ready.isEmpty
                                ? (e.state == .live
                                    ? "Take a photo here and it joins the night at the minute you took it."
                                    : "Only photos you took there, with Papped's camera, can be added now.")
                                : left == 0
                                    ? "That's all ten. Tap one to swap it out."
                                    : "Tap the ones you want in. \(left) of \(Event.limit) left."
                        )
                        .font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.top, 8).contentTransition(.numericText())
                        if !rolls.isEmpty {
                            Button {
                                router.event = id; router.adding = false; router.open(.darkroom(Array(rolls.prefix(Store.perRoll))))
                            } label: {
                                HStack {
                                    Text(rolls.count == 1 ? "1 still to develop" : "\(rolls.count) still to develop"); Spacer();
                                    Image(systemName: "chevron.right")
                                }.font(.fig(18)).foregroundStyle(Color.card).padding(.horizontal, 20).frame(minHeight: 58).background(
                                    Tone.red.color)
                            }.buttonStyle(.plain).padding(.top, 22)
                        }
                        LazyVGrid(columns: [.init(spacing: 14), .init(spacing: 14), .init()], spacing: 14) {
                            ForEach(ready) { s in
                                let on = store.isPosted(s.id, at: id)
                                Button {
                                    withAnimation(.settle) { if on { store.unpost(s.id, from: id) } else { store.post(s.id, to: id) } }
                                } label: {
                                    Photo(print: store.print(s)).aspectRatio(0.8, contentMode: .fit).padding(5).padding(.bottom, 12)
                                        .background(Color.card).overlay { GreaseRing(on: on, width: 5).padding(4) }.shadow(
                                            color: .ink.opacity(0.22), radius: 5, y: 3
                                        ).opacity(!on && left == 0 ? 0.45 : 1)
                                }.buttonStyle(.plain).disabled(!on && left == 0).accessibilityLabel("\(s.who), \(s.date.clock)")
                                    .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }.padding(.top, 24)
                    }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 110)
                }.scrollIndicators(.hidden)
                Paper().ignoresSafeArea()
                VStack {
                    Spacer()
                    if e.state == .live {
                        Button {
                            router.event = id; router.adding = false; router.open(.camera(nil))
                        } label: {
                            Text("Take one now").font(.fig(18)).foregroundStyle(Color.card).frame(maxWidth: .infinity, minHeight: 42)
                        }.buttonStyle(.glassProminent).tint(.ink).padding(.horizontal, 22).padding(.bottom, 10)
                    }
                }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible).sensoryFeedback(
                .selection, trigger: store.posts(at: id).count)
        }
    }
}
