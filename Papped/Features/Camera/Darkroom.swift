import CoreMotion
import SwiftUI

/// Develops by itself in a few seconds, faster if you rock the phone.
@Observable final class Tray {
    var progress = 0.0
    var x = 0.0
    var y = 0.0
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var timer: Timer?
    /// How long it takes if you hold still, and what else should happen on the way.
    @ObservationIgnored private let step: Double
    @ObservationIgnored var tick: ((Double) -> Void)?
    init(seconds: Double = 4.5) { step = 1 / (seconds * 60) }
    func start() {
        guard timer == nil else { return }
        if motion.isDeviceMotionAvailable { motion.deviceMotionUpdateInterval = 1 / 60; motion.startDeviceMotionUpdates() }
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.move() }
    }
    private func move() {
        var rate = 0.0
        if let m = motion.deviceMotion {
            rate = min(3, abs(m.rotationRate.x) + abs(m.rotationRate.y))
            x += (max(-1, min(1, m.gravity.x * 2)) - x) * 0.07; y += (max(-1, min(1, (m.gravity.y + 0.7) * 2)) - y) * 0.07
        }
        if progress < 1 { progress = min(1, progress + step + rate * step); tick?(progress) }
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
    @State private var picked: Set<UUID> = []

    private var ready: Bool { tray.progress >= 1 }
    private let lamp = Color(red: 0.92, green: 0.15, blue: 0.08)

    var body: some View {
        let g = screen, top = screen.top
        Group {
            Page {
                ZStack(alignment: .top) {
                    Stock(.paper)
                    ZStack {
                        RadialGradient(
                            colors: [
                                Color(red: 0.72, green: 0.09, blue: 0.04), Color(red: 0.36, green: 0.03, blue: 0.02),
                                Color(red: 0.12, green: 0.01, blue: 0.01),
                            ], center: .init(x: 0.5, y: 0), startRadius: 0, endRadius: 760)
                    }.opacity(lit ? 0 : 1)
                    many(g.size, top)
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
                    footer.padding(.horizontal, 22).padding(.bottom, 14)
                }
            }
        }
        .onAppear {
            if Camera.isTest, let g = Camera.testScreen, g != "roll" {
                tray.progress = 1; lit = true;
                if g == "rolllit" { picked = Set(shots.prefix(2).map(\.id)) }
            }; tray.start(); UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            tray.stop(); UIApplication.shared.isIdleTimerDisabled = false
        }
        .feel(.develop, ready).feel(.light, lit)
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

    private func many(_ s: CGSize, _ top: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(lit ? "Circle the keepers." : "").font(.fig(40)).tracking(-0.8).foregroundStyle(Color.ink).padding(.horizontal, 20)
                    .padding(.top, top + 20).frame(minHeight: top + 76, alignment: .bottomLeading)
                Text(lit ? "drag the glass, tap a photo" : "").font(.pen(29)).foregroundStyle(Color.pencil).padding(.horizontal, 20).frame(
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
                    Text(picked.isEmpty ? "Save without printing" : "Print \(picked.count)").font(.fig(18)).foregroundStyle(Color.paper)
                        .frame(
                            maxWidth: .infinity, minHeight: 46
                        ).contentTransition(.numericText())
                }.buttonStyle(.glassProminent).tint(.ink)
            }.animation(.easeInOut(duration: 0.3), value: picked.count).expose(0.6)
        }
    }
    private func develop() { store.set(Set(shots.map(\.id)), .sheet); store.set(picked, .printed); store.queue(picked) }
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
                .feel(.tick, over)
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
        }.padding(.vertical, 8).frame(width: width).background { Stock(.film) }
    }
}
