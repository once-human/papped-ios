import SwiftUI

/// Somebody caught you. The print comes up in your hands, the lights come on by themselves, and you decide what happens to it.
struct Caught: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.screen) private var screen
    let shot: Shot
    var finish: () -> Void
    @State private var tray = Tray(seconds: 2.5)
    @State private var lit = false
    /// Coming apart, and then falling.
    @State private var split = false
    @State private var torn = false
    @State private var fell = false
    @State private var kept = false
    @State private var lean = CGSize.zero
    @State private var hum = Feel.Drag()

    var body: some View {
        let w = screen.size.width - 104, h = w * 1.2725
        Page {
            ZStack(alignment: .top) {
                Stock(.paper)
                RadialGradient(
                    colors: [
                        Color(red: 0.72, green: 0.09, blue: 0.04), Color(red: 0.36, green: 0.03, blue: 0.02),
                        Color(red: 0.12, green: 0.01, blue: 0.01),
                    ], center: .init(x: 0.5, y: 0), startRadius: 0, endRadius: 760
                ).opacity(lit ? 0 : 1)
                print(w, h).padding(.top, screen.top + 40)
            }.frame(width: screen.size.width, height: screen.size.height).physical()
        } glass: {
            VStack(spacing: 0) {
                HStack {
                    Button(action: finish) { Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28) }.buttonStyle(.glass)
                        .accessibilityLabel("Decide later");
                    Spacer()
                }.padding(.horizontal, 16).environment(\.colorScheme, lit ? .light : .dark)
                Spacer()
                if lit, !torn, !kept { choose.transition(.opacity.combined(with: .offset(y: 18))) }
            }
        }
        .onAppear {
            tray.tick = { p in if !lit { hum.move(0.12 + 0.55 * p * p, rough: 0.15) } }
            if Camera.isTest, Camera.testScreen != "one" || calm { tray.progress = 1 }
            tray.start(); UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            tray.stop(); hum.stop(); UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: tray.progress >= 1, initial: true) { _, r in
            guard r, !lit else { return }; hum.stop(); Feel.play(.light);
            withAnimation(.easeOut(duration: calm ? 0.2 : 0.55)) { lit = true }
        }
    }
    private var choose: some View {
        VStack(spacing: 6) {
            Text("Got you.").font(.fig(46)).tracking(-1.4)
            Text("By \(shot.by), \(shot.date.spoken). Keep it and your friends see it.").font(.fig(17, .regular)).foregroundStyle(
                Color.soft
            )
            .multilineTextAlignment(.center).padding(.bottom, 14)
            HStack(spacing: 12) {
                Button {
                    tear()
                } label: {
                    Text("Tear it up").font(.fig(18)).frame(maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.glass)
                Button {
                    keep()
                } label: {
                    Text("Keep it").font(.fig(18)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.glassProminent).tint(.ink)
            }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 14)
    }
    /// The shadows come first, the way they do in a tray, and the light parts last.
    private func print(_ w: CGFloat, _ h: CGFloat) -> some View {
        let p = store.print(shot), t = lit ? 1 : tray.progress, d = t * t * (3 - 2 * t)
        let card = VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color(red: 0.92, green: 0.89, blue: 0.83); Photo(print: p).opacity(d).contrast(0.55 + 0.45 * d).brightness(0.22 * (1 - d))
            }.frame(width: w, height: h)
            Text(p.caption).font(.pen(32)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.6).opacity(lit ? 1 : 0).padding(
                .horizontal, 6
            ).frame(width: w, height: 54, alignment: .leading)
        }.padding([.horizontal, .top], 12).background { Stock(.card) }.overlay {
            Color(red: 0.92, green: 0.15, blue: 0.08).blendMode(.multiply).opacity(lit ? 0 : 1).allowsHitTesting(false)
        }.compositingGroup()
        // It hangs from your fingers: it moves with the phone, and gives a little when you pull it.
        let x = calm ? 0 : tray.x * (lit ? 5 : 12), y = calm ? 0 : -tray.y * (lit ? 3 : 9)
        return ZStack {
            // One piece until it's being torn. Two halves side by side would show the join.
            if !split { card }
            if split {
                card.mask { Tear(left: true) }.offset(x: torn ? -22 : 0, y: fell ? screen.size.height : torn ? 10 : 0).rotationEffect(
                    .degrees(fell ? -24 : torn ? -5 : 0), anchor: .bottomLeading)
            }
            if split {
                card.mask { Tear(left: false) }.offset(x: torn ? 22 : 0, y: fell ? screen.size.height * 1.1 : torn ? 18 : 0).rotationEffect(
                    .degrees(fell ? 28 : torn ? 6 : 0), anchor: .bottomTrailing)
            }
        }
        .compositingGroup().shadow(color: .black.opacity(0.3), radius: 14, x: x * 0.4, y: 9)
        .rotation3DEffect(.degrees(calm ? 0 : tray.y * 4 - lean.height * 0.05), axis: (1, 0, 0), perspective: 0.5)
        .rotation3DEffect(.degrees(calm ? 0 : tray.x * 5 + lean.width * 0.05), axis: (0, 1, 0), perspective: 0.5)
        .offset(x: x + lean.width * 0.35, y: y + lean.height * 0.35).rotationEffect(.degrees(calm ? 0 : tray.x * 1.6 + lean.width * 0.02))
        .scaleEffect(kept ? 0.1 : 1).offset(
            x: kept ? screen.size.width * 0.37 : 0, y: kept ? screen.size.height - screen.top - h * 0.5 - 106 : 0
        )
        .gesture(
            DragGesture().onChanged { g in
                guard lit, !torn, !kept else { return }; let far = hypot(g.translation.width, g.translation.height); lean = g.translation;
                hum.move(min(0.5, far / 500), rough: 0.35)
            }.onEnded { _ in
                hum.stop(); guard lean != .zero else { return }; Feel.play(.stick);
                withAnimation(.spring(duration: 0.45, bounce: 0.35)) { lean = .zero }
            }
        )
        .accessibilityElement().accessibilityLabel(lit ? p.caption : "Coming up")
    }
    private func keep() {
        Feel.play(.lift); store.set([shot.id], .printed)
        withAnimation(calm ? .easeOut(duration: 0.2) : .timingCurve(0.5, 0, 0.25, 1, duration: 0.5)) { kept = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + (calm ? 0.2 : 0.46)) {
            Feel.play(.stick); finish()
        }
    }
    private func tear() {
        split = true; Feel.play(.tear)
        DispatchQueue.main.async { apart() }
    }
    private func apart() {
        withAnimation(.timingCurve(0.3, 0, 0.6, 1, duration: calm ? 0.2 : 0.45)) { torn = true }
        withAnimation(.easeIn(duration: calm ? 0.2 : 0.4).delay(calm ? 0 : 0.42)) { fell = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + (calm ? 0.3 : 0.88)) {
            store.remove(shot); finish()
        }
    }
}
