import CoreMotion
import SwiftUI

/// Develops by itself in a few seconds, faster if you rock the phone.
@Observable final class Tray {
    var progress = 0.0
    var x = 0.0
    var y = 0.0
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var timer: Timer?
    func start() {
        guard timer == nil else { return }
        if motion.isDeviceMotionAvailable { motion.deviceMotionUpdateInterval = 1 / 60; motion.startDeviceMotionUpdates() }
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
    }
    private func tick() {
        var rate = 0.0
        if let m = motion.deviceMotion {
            rate = min(3, abs(m.rotationRate.x) + abs(m.rotationRate.y))
            x += (max(-1, min(1, m.gravity.x * 2)) - x) * 0.07; y += (max(-1, min(1, (m.gravity.y + 0.7) * 2)) - y) * 0.07
        }
        if progress < 1 { progress = min(1, progress + 0.0034 + rate * 0.0034) }
    }
    func stop() { timer?.invalidate(); timer = nil; motion.stopDeviceMotionUpdates() }
}

/// Photos come up under red light, then you choose what to keep.
struct Darkroom: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.screen) private var screen
    let shots: [Shot]
    var finish: () -> Void
    var toArticle: () -> Void
    @State private var tray = Tray()
    @State private var lit = false
    @State private var torn = false
    @State private var picked: Set<UUID> = []
    @State private var counting = false
    @State private var count = 0
    @State private var isNew = true
    @State private var example = false

    private var single: Shot? { !shots.isEmpty && shots[0].ofMe ? shots[0] : nil }
    private var ready: Bool { tray.progress >= 1 }
    private let lamp = Color(red: 0.92, green: 0.15, blue: 0.08)

    var body: some View {
        let g = screen, top = screen.top
        Group {
            Page {
                ZStack(alignment: .top) {
                    Color.paper
                    ZStack {
                        RadialGradient(
                            colors: [
                                Color(red: 0.72, green: 0.09, blue: 0.04), Color(red: 0.36, green: 0.03, blue: 0.02),
                                Color(red: 0.12, green: 0.01, blue: 0.01),
                            ], center: .init(x: 0.5, y: 0), startRadius: 0, endRadius: 760)
                    }.opacity(lit ? 0 : 1)
                    if single != nil { one(g.size).padding(.top, top + 34) } else { many(g.size, top) }
                    if counting, let s = single { tally(s).transition(.opacity) }
                }.frame(width: screen.size.width, height: screen.size.height).physical()
            } glass: {
                VStack(alignment: .leading, spacing: 0) {
                    if !lit {
                        HStack {
                            Button(action: finish) { Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28) }.buttonStyle(
                                .glass(.clear)
                            )
                            .accessibilityLabel("Leave it in the tray");
                            Spacer()
                        }.padding(.horizontal, 16).environment(\.colorScheme, .dark).foregroundStyle(.white)
                    }
                    Spacer()
                    if counting {
                        Button {
                            finish()
                        } label: {
                            Text("Put it on my profile").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 46)
                        }.buttonStyle(.glass(.clear)).padding(.horizontal, 22).padding(.bottom, 14).expose(1.2)
                    } else if !torn {
                        footer.padding(.horizontal, 22).padding(.bottom, 14)
                    }
                }
            }
        }
        .onAppear {
            if Camera.isTest, let g = Camera.testScreen, g != "roll", g != "one" {
                tray.progress = 1; lit = true; if g == "tally", let s = single { keep(s) };
                if g == "rolllit" { picked = Set(shots.prefix(2).map(\.id)) }
            }; tray.start(); UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            tray.stop(); UIApplication.shared.isIdleTimerDisabled = false
        }
        .sensoryFeedback(.success, trigger: ready).sensoryFeedback(.impact(weight: .medium), trigger: lit).sensoryFeedback(
            .impact(weight: .heavy), trigger: count)
    }

    /// Each frame comes up at its own pace.
    private func dev(_ i: Int) -> Double {
        let d = Double(i % 5) * 0.09; let t = max(0, min(1, (tray.progress - d) / (1 - 0.36))); return t * t * (3 - 2 * t)
    }

    private func latent(_ p: Print, _ i: Int) -> some View {
        ZStack {
            Color(red: 0.92, green: 0.89, blue: 0.83)
            Photo(print: p).opacity(dev(i)).contrast(0.55 + 0.45 * dev(i)).brightness(0.22 * (1 - dev(i)))
        }
    }

    private func one(_ s: CGSize) -> some View {
        let p = store.print(shots[0]), w = s.width - 104, h = w * 1.2725
        let card = VStack(alignment: .leading, spacing: 0) {
            latent(p, 0).frame(width: w, height: h)
            Text(p.caption).font(.pen(32)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.6).opacity(lit ? 1 : 0).padding(
                .horizontal, 6
            ).frame(width: w, height: 54, alignment: .leading)
        }.padding([.horizontal, .top], 12).background(Color.card).overlay {
            lamp.blendMode(.multiply).opacity(lit ? 0 : 1).allowsHitTesting(false)
        }.compositingGroup()
        return ZStack {
            RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.42)).overlay(
                RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.1))
            ).frame(width: w + 64, height: h + 106).opacity(lit ? 0 : 1)
            ZStack {
                card.mask { Tear(left: true) }.offset(x: torn ? -26 : 0, y: torn ? 18 : 0).rotationEffect(
                    .degrees(torn ? -5 : 0), anchor: .bottomLeading)
                card.mask { Tear(left: false) }.offset(x: torn ? 26 : 0, y: torn ? 30 : 0).rotationEffect(
                    .degrees(torn ? 6 : 0), anchor: .bottomTrailing)
            }
            .opacity(torn ? 0 : 1).animation(torn ? .easeIn(duration: 0.5).delay(0.45) : nil, value: torn)
            .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
            .offset(x: lit || calm ? 0 : tray.x * 12, y: lit || calm ? 0 : -tray.y * 9).rotationEffect(
                .degrees(lit || calm ? 0 : tray.x * 1.6))
        }.frame(maxWidth: .infinity)
    }

    private func many(_ s: CGSize, _ top: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(lit ? "Circle the keepers." : "").font(.fig(40)).tracking(-0.8).foregroundStyle(Color.ink).padding(.horizontal, 20)
                    .padding(.top, top + 20).frame(minHeight: top + 76, alignment: .bottomLeading)
                Text(lit ? "drag the loupe, tap a frame" : "").font(.pen(29)).foregroundStyle(Color.pencil).padding(.horizontal, 20).frame(
                    height: 44)
                ContactSheet(
                    prints: shots.map(store.print), width: s.width, loupe: lit, circled: Set(picked.map(\.uuidString)),
                    labels: { $0.shot?.who ?? "" }, frame: { p, i in AnyView(latent(p, i)) }
                ) { p in
                    guard lit, let id = p.shot?.id else { return }
                    if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
                }
                .overlay { lamp.blendMode(.multiply).opacity(lit ? 0 : 0.95).allowsHitTesting(false) }.compositingGroup()
                .rotationEffect(.degrees(lit || calm ? 0 : tray.x * 1.1)).offset(
                    x: lit || calm ? 0 : tray.x * 8, y: lit || calm ? 0 : -tray.y * 6)
                Color.clear.frame(height: 210)
            }
        }.scrollIndicators(.hidden)
    }

    @ViewBuilder private var footer: some View {
        if !lit {
            VStack(alignment: .leading, spacing: 8) {
                Text(ready ? "There it is." : "Rock the tray.").font(.fig(42)).tracking(-0.9).contentTransition(.opacity)
                Text(ready ? "Turn the lights on when you're ready." : "Tilt your phone gently, or just wait.").font(.fig(18, .regular))
                    .padding(.bottom, 14).contentTransition(.opacity)
                Button {
                    withAnimation(.easeInOut(duration: 1.1)) { lit = true }
                } label: {
                    Text("Lights on").font(.fig(18)).frame(maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.glass(.clear))
            }.foregroundStyle(Color(red: 1, green: 0.89, blue: 0.84)).animation(.easeInOut(duration: 0.6), value: ready).environment(
                \.colorScheme, .dark)
        } else if let s = single {
            VStack(spacing: 6) {
                Text("Got you.").font(.fig(42)).tracking(-0.9)
                Text("Nobody else sees this until you keep it.").font(.fig(17, .regular)).foregroundStyle(Color.soft).padding(.bottom, 14)
                HStack(spacing: 12) {
                    Button {
                        tear(s)
                    } label: {
                        Text("Tear it up").font(.fig(18)).frame(maxWidth: .infinity, minHeight: 46)
                    }.buttonStyle(.glass(.clear))
                    Button {
                        keep(s)
                    } label: {
                        Text("Keep it").font(.fig(18)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 46)
                    }.buttonStyle(.glassProminent).tint(.ink)
                }
            }.foregroundStyle(Color.ink).expose(0.5)
        } else {
            let event = shots.first?.event != nil
            VStack(spacing: 6) {
                if !event, picked.count > 1 {
                    Button("Print them and start an article") {
                        develop(); store.addToDraft(picked); toArticle()
                    }.font(.fig(16)).foregroundStyle(Color.ink).frame(minHeight: 40).transition(.opacity)
                }
                Button {
                    develop(); event && !picked.isEmpty ? toArticle() : finish()
                } label: {
                    Text(picked.isEmpty ? "Keep them as negatives" : "Print \(picked.count)").font(.fig(18)).foregroundStyle(Color.paper)
                        .frame(
                            maxWidth: .infinity, minHeight: 46
                        ).contentTransition(.numericText())
                }.buttonStyle(.glassProminent).tint(.ink)
            }.animation(.easeInOut(duration: 0.3), value: picked.count).expose(0.6)
        }
    }
    private func develop() { store.set(Set(shots.map(\.id)), .sheet); store.set(picked, .printed); store.queue(picked) }
    /// Your number goes up only when somebody new has caught you.
    private func tally(_ s: Shot) -> some View {
        ZStack {
            Color(red: 0.8, green: 0.15, blue: 0.09)
            VStack(alignment: .leading, spacing: 0) {
                Text("Papped by").font(.fig(46)).tracking(-1.4)
                Text("\(count)").font(.fig(270)).tracking(-16).monospacedDigit().contentTransition(.numericText()).lineLimit(1)
                    .minimumScaleFactor(0.4).frame(height: 270)
                Text(
                    example
                        ? "That one was an example. Real ones count."
                        : isNew ? "\(s.by) is new. That counts." : "\(s.by) again. Same number, better photo."
                ).font(.pen(38)).padding(.top, 6)
            }.foregroundStyle(Color.card).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 60)
        }
    }
    private func keep(_ s: Shot) {
        let was = store.pappedBy; count = was; store.set([s.id], .printed); isNew = store.pappedBy > was; example = s.example == true
        withAnimation(.easeInOut(duration: 0.8)) { counting = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 1.1)) { count = store.pappedBy }
        }
    }
    private func tear(_ s: Shot) {
        withAnimation(.timingCurve(0.5, 0, 0.6, 1, duration: 0.95)) { torn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            store.remove(s); finish()
        }
    }
}

struct Tear: Shape {
    let left: Bool
    func path(in r: CGRect) -> Path {
        let e: [(CGFloat, CGFloat)] = [
            (0.54, 0), (0.505, 0.09), (0.55, 0.19), (0.5, 0.3), (0.535, 0.41), (0.48, 0.53), (0.525, 0.64), (0.475, 0.76), (0.52, 0.88),
            (0.49, 1),
        ]
        var p = Path(); p.move(to: CGPoint(x: left ? 0 : r.width, y: 0))
        for (x, y) in e { p.addLine(to: CGPoint(x: x * r.width, y: y * r.height)) }
        p.addLine(to: CGPoint(x: left ? 0 : r.width, y: r.height)); p.closeSubpath(); return p
    }
}

/// Strips of film under a loupe made of actual Liquid Glass.
struct ContactSheet: View {
    let prints: [Print]
    let width: CGFloat
    var loupe = true
    var circled: Set<String> = []
    var labels: (Print) -> String = { $0.by }
    var frame: (Print, Int) -> AnyView = { p, _ in AnyView(Photo(print: p)) }
    var tap: (Print) -> Void
    @State private var at: CGPoint?
    @State private var from: CGPoint?
    @State private var over: String?
    private let gap: CGFloat = 6, lens: CGFloat = 148, zoom: CGFloat = 2.3
    private var cell: CGFloat { (width - 16 - gap * 2) / 3 }
    private var rowH: CGFloat { cell * 1.12 + 26 + 18 + 22 }
    private var height: CGFloat { CGFloat((prints.count + 2) / 3) * rowH + 16 }

    var body: some View {
        let p = at ?? CGPoint(x: 8 + CGFloat(min(prints.count, 3) - 1) * (cell + gap) + cell / 2, y: 30 + cell * 0.56)
        ZStack(alignment: .topLeading) {
            strips(live: true)
            if loupe {
                ZStack {
                    strips(live: false).overlay { Paper(strength: 0.6) }.scaleEffect(
                        zoom, anchor: UnitPoint(x: p.x / width, y: p.y / height)
                    )
                    .frame(width: width, height: height).offset(x: width / 2 - p.x, y: height / 2 - p.y)
                    .frame(width: lens, height: lens).clipShape(Circle())
                    Circle().fill(.clear).glassEffect(.clear.interactive(), in: .circle)
                    Circle().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.85), .white.opacity(0.1), .white.opacity(0.4)], startPoint: .topLeading,
                            endPoint: .bottomTrailing), lineWidth: 2)
                }
                .frame(width: lens, height: lens).contentShape(Circle()).shadow(color: .black.opacity(0.55), radius: 14, y: 10)
                .position(p)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 3).onChanged { v in
                        let s = from ?? p; if from == nil { from = p }
                        at = CGPoint(x: min(width, max(0, s.x + v.translation.width)), y: min(height, max(0, s.y + v.translation.height)))
                        over = hit(at!)?.id
                    }.onEnded { _ in from = nil }
                )
                .onTapGesture { if let h = hit(p) { tap(h) } }
                .sensoryFeedback(.selection, trigger: over)
                .accessibilityLabel("Loupe").accessibilityHint("Drag to magnify the contact sheet").transition(.opacity)
            }
        }.frame(width: width, height: height)
    }
    private func hit(_ p: CGPoint) -> Print? {
        let r = Int((p.y - 8) / rowH), c = Int((p.x - 8) / (cell + gap)), i = r * 3 + min(2, max(0, c));
        return prints.indices.contains(i) ? prints[i] : nil
    }
    private func strips(live: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: prints.count, by: 3)), id: \.self) { r in
                VStack(spacing: 0) {
                    Holes().frame(height: 22)
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(r..<min(r + 3, prints.count), id: \.self) { i in
                            VStack(spacing: 0) {
                                frame(prints[i], i).frame(width: cell, height: cell * 1.12).clipped()
                                    .overlay { GreaseRing(on: circled.contains(prints[i].id)).padding(3) }
                                Text(labels(prints[i])).font(.fig(13)).foregroundStyle(Color(red: 0.94, green: 0.64, blue: 0.29)).lineLimit(
                                    1
                                ).frame(height: 26)
                            }
                            .contentShape(Rectangle()).onTapGesture { if live { tap(prints[i]) } }
                            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityHidden(!live)
                        }
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 8)
                    Holes().frame(height: 18)
                }.frame(height: rowH)
            }
        }.padding(.vertical, 8).frame(width: width).background(Color.film)
    }
}
