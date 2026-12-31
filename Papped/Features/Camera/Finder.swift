import SwiftUI

/// The viewfinder and the shutter. It's pointed at nobody: you take the photo first, and say who's in it afterwards.
struct CameraScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @Environment(Router.self) private var router
    @Environment(Pull.self) private var pull
    @ObservedObject var camera: Camera
    /// Set when a friend is holding your phone to catch you.
    var catcher: String?
    /// Set when you're shooting for an event.
    var event: Event?
    var develop: ([Shot]) -> Void
    var cancel: () -> Void
    var openLast: (Shot) -> Void = { _ in }
    @State private var last: Shot?
    /// The one that just came out, waiting to hear who's in it.
    @State private var asked: Asked?
    /// Somebody's profile sent you here, so it's already for them.
    @State private var aim: Friend?
    @State private var lens = 0.0
    @State private var open = false
    @State private var from: Double?
    @State private var at = CGPoint(x: 0.5, y: 0.42)
    @State private var wind: CGFloat = 1
    @State private var shut = false
    @State private var busy = false
    @State private var naming = false
    @State private var newName = ""
    @State private var failed = false

    private var subject: String { aim?.name ?? Store.nobody }
    private var roll: [Shot] { event == nil ? store.roll : store.roll.filter { $0.event == event?.id } }
    private var plain: Bool { catcher == nil && event == nil }
    private var dark: Bool { store.data.dark == true || event != nil }
    private var canShoot: Bool { !busy && camera.status == .ready }

    var body: some View {
        let w = screen.size.width, h = w * 1.2725, foot = plain ? Root.peek(screen) + 8 : max(20, screen.bottom + 4)
        // The film starts just under the clock. A little room, then the lenses and the shutter. Whatever is left goes at the very bottom.
        let spare = max(8, screen.size.height - foot - (event == nil ? 136 : 172) - h - 36), low = min(spare, max(8, screen.top - 15))
        // On a bigger iPhone the photo comes down with the shutter, so they stay together.
        let top = max(low, spare - 40), gap = min(16, spare - top), rest = min(24, spare - top - gap)
        Page(live: true) {
            VStack(spacing: 0) {
                Color.clear.frame(height: top)
                VStack(spacing: 0) {
                    Holes(phase: -wind * (w + 12))
                    ZStack {
                        finder.frame(width: w, height: h).overlay { Color.black.opacity(open ? 0 : 1) }.overlay { frameLines(w, h) }
                            .contentShape(Rectangle())
                            .onTapGesture { p in
                                look(at: CGPoint(x: p.x / w, y: p.y / h))
                            }
                            .gesture(
                                MagnifyGesture().onChanged { v in
                                    let f = from ?? camera.zoom; if from == nil { from = f };
                                    camera.zoom(f * v.magnification, smooth: false)
                                }.onEnded { _ in from = nil }
                            )
                            .offset(x: (1 - wind) * (w + 12))
                        exposed.frame(width: w, height: h).offset(x: -wind * (w + 12))
                        Color.black.opacity(shut ? 1 : 0)
                    }.frame(width: w, height: h).clipped()
                    Holes(phase: -wind * (w + 12))
                }.background { Stock(.film) }
                Spacer(minLength: 0)
            }.frame(width: w, height: screen.size.height).background { Stock(Color(red: 0.07, green: 0.06, blue: 0.055)) }.physical()
        } glass: {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        settle(); cancel()
                    } label: {
                        Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28)
                    }.buttonStyle(.glass(.clear)).accessibilityLabel("Close the camera")
                    Spacer(minLength: 0)
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button {
                                camera.mono.toggle()
                            } label: {
                                Text(camera.mono ? "B&W" : "Colour").frame(minWidth: 52, minHeight: 28)
                            }.accessibilityLabel(camera.mono ? "Black and white film" : "Colour film")
                            Button {
                                camera.flash.toggle()
                            } label: {
                                Image(systemName: camera.flash ? "bolt.fill" : "bolt.slash").contentTransition(.symbolEffect(.replace))
                                    .frame(minWidth: 28, minHeight: 28)
                            }.accessibilityLabel(camera.flash ? "Flash on" : "Flash off")
                        }.buttonStyle(.glass(.clear))
                    }
                }.font(.fig(15)).padding(.horizontal, 16).padding(.top, top + 30)
                Color.clear.frame(height: h - 34 + gap)
                controls
                if catcher == nil, let event {
                    Text("at \(event.title)").font(.pen(27))
                        .foregroundStyle(Color.envelope).lineLimit(
                            1
                        ).minimumScaleFactor(0.7).padding(.horizontal, 24)
                }
                Spacer(minLength: foot + rest)
            }.frame(width: w, height: screen.size.height).foregroundStyle(.white).physical()
            if let a = asked {
                // It sits on the lower half of the picture, and the shutter under it still works.
                VStack(spacing: 0) {
                    Color.clear.frame(height: top + 18)
                    WhosThis(asked: a, dark: dark, flipped: camera.front) { naming = true }.id(a.id).frame(width: w, height: h)
                    Spacer(minLength: 0)
                }.frame(width: w, height: screen.size.height).physical()
            }
        }
        .background(Color.film.ignoresSafeArea()).environment(\.colorScheme, .dark)
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .global).onChanged { g in
                // Only up, and only if it started out going up.
                if plain, from == nil, pull.held || (g.translation.height < -20 && -g.translation.height > abs(g.translation.width) * 1.6) {
                    pull.move(min(0, g.translation.height), screen.size.height)
                }
            }.onEnded { g in if pull.held { router.let(go: g, pull) } }
        )
        .onChange(of: camera.mono) { _, v in store.data.mono = v }.onChange(of: camera.flash) { _, v in store.data.flash = v }
        .onAppear {
            camera.turn(false); camera.mono = store.data.mono ?? false; camera.flash = store.data.flash ?? true;
            aim = router.aim.flatMap { id in store.friends.first { $0.id == id } }; router.aim = nil
            #if DEBUG
                if Camera.isTest, Camera.testScreen?.hasPrefix("ask") == true { shoot() }
            #endif
        }
        // Nothing you've answered is left hanging because you closed the camera.
        .onDisappear { settle() }.onChange(of: phase) { _, p in if p != .active { store.sendHeld() } }
        .onChange(of: camera.status, initial: true) { _, s in if s != .idle { withAnimation(.easeOut(duration: 0.2)) { open = true } } }
        .feel(.snap, camera.front).feel(.tick, camera.mono).feel(camera.flash, on: .focus, off: .tick)
        .onChange(of: camera.zoom) { a, b in
            // A firm stop at each lens, and light clicks between them.
            if camera.lenses.contains(where: { ($0 - a) * ($0 - b) <= 0 && $0 != a }) {
                Feel.play(.focus)
            } else if Int(a * 10) != Int(b * 10) {
                Feel.notch(0.1)
            }
        }
        .alert("Who is it?", isPresented: $naming) {
            TextField("Their name", text: $newName)
            Button("That’s them") {
                let n = newName.trimmed; newName = ""; guard !n.isEmpty, let a = asked else { return }
                withAnimation(.settle) { a.wait(for: n, store) }
            }
            Button("Cancel", role: .cancel) { newName = "" }
        } message: {
            Text("They don’t have to be on Papped. The photo waits here until they are.")
        }
        .alert("That one didn’t come out", isPresented: $failed) {
            Button("Try again") {}
        } message: {
            Text("The camera wasn’t available. It can’t run while you’re using iPhone Mirroring.")
        }
    }
    /// Whatever you've said about the last one is final, and the question goes away.
    private func settle() { asked?.done(store); store.sendHeld() }
    private func look(at p: CGPoint) { Feel.play(.focus); at = p; camera.focus(CGPoint(x: p.y, y: 1 - p.x)); aimed() }
    /// Only the brackets move. The picture itself stays clear.
    private func aimed() { guard !calm else { return }; lens = 1; withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.7)) { lens = 0 } }

    private func frameLines(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            Corners(arm: 38).stroke(.white.opacity(0.92), lineWidth: 2).padding(.horizontal, 24).padding(.top, 78).padding(.bottom, 24)
            Corners(arm: 18).stroke(.white, lineWidth: 2).frame(width: 76, height: 76).scaleEffect(1 + lens * 0.55).opacity(1 - lens * 0.4)
                .position(x: at.x * w, y: at.y * h).animation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.5), value: at)
        }.opacity(asked == nil ? 1 : 0).allowsHitTesting(false)
    }
    @ViewBuilder private var finder: some View {
        switch camera.status {
        case .denied:
            VStack(spacing: 16) {
                Text("Papped can’t see anyone.").font(.fig(28)); Text("Allow the camera in Settings.").font(.fig(17, .regular))
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(
                    .glass(.clear))
            }.foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background { Stock(.film) }
        case .unavailable:
            Text("No camera here.").font(.fig(24)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background
            { Stock(.film) }
        default:
            if Camera.isTest {
                Photo(print: Print(id: "t", asset: "hiding"))
            } else {
                Preview(session: camera.session).saturation(camera.mono ? 0 : 1).accessibilityLabel("Viewfinder")
            }
        }
    }
    private var exposed: some View {
        ZStack(alignment: .bottomTrailing) {
            Undeveloped()
            if dark {
                Text("\(max(1, roll.count))").font(.fig(17)).foregroundStyle(Color(red: 0.95, green: 0.64, blue: 0.3)).padding(16)
            }
        }
    }
    private var lenses: some View {
        HStack(spacing: 2) {
            let current = camera.lenses.last { $0 <= camera.zoom + 0.05 } ?? camera.lenses.first
            ForEach(camera.lenses, id: \.self) { z in
                let on = z == current
                Button {
                    camera.zoom(z)
                } label: {
                    Text(on ? "\(camera.zoom.formatted(.number.precision(.fractionLength(0...1))))x" : z == 0.5 ? ".5" : z.formatted())
                        .font(
                            .fig(15)
                        ).monospacedDigit().foregroundStyle(on ? Color.envelope : .white).frame(width: 46, height: 40).contentShape(
                            Rectangle())
                }.buttonStyle(Dips()).accessibilityLabel("\(z.formatted()) times zoom")
            }
        }.padding(.horizontal, 4).glassEffect(.clear, in: .capsule)
    }
    private var controls: some View {
        VStack(spacing: 4) {
            Group {
                if let catcher {
                    Text("\(catcher), catch \(store.data.name).").font(.fig(26)).multilineTextAlignment(.center).padding(.horizontal, 24)
                } else if let aim, asked == nil {
                    // Sent here from their profile. One tap and it's for nobody again.
                    Button {
                        withAnimation(.settle) { self.aim = nil }; Feel.play(.peel)
                    } label: {
                        HStack(spacing: 8) {
                            FaceStamp(friend: aim, size: 28); Text("Catching \(aim.name)").font(.fig(16)).lineLimit(1);
                            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                        }.frame(minHeight: 28)
                    }.buttonStyle(.glass(.clear)).accessibilityLabel("Catching \(aim.name). Tap to stop.")
                } else {
                    lenses
                }
            }.frame(height: 44)
            HStack {
                Group {
                    if catcher == nil {
                        Button {
                            withAnimation(.spring(duration: 0.5, bounce: 0.3)) { camera.turn(!camera.front) }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 19, weight: .medium)).rotationEffect(
                                .degrees(camera.front ? 180 : 0)
                            ).frame(
                                width: 34, height: 38)
                        }.buttonStyle(.glass(.clear)).buttonBorderShape(.circle).accessibilityLabel(
                            camera.front ? "Use the back camera" : "Use the front camera")
                    } else {
                        Color.clear
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button(aim.map { "Pap \($0.name)" } ?? "Take it", action: shoot).buttonStyle(Shutter()).opacity(
                    canShoot || busy ? 1 : 0.45
                ).disabled(!canShoot)
                Group {
                    if catcher == nil, dark, !roll.isEmpty {
                        Button {
                            settle(); asked = nil; develop(Array(roll.prefix(Store.perRoll)))
                        } label: {
                            Text("Develop \(roll.count)").font(.fig(15)).lineLimit(1).fixedSize().frame(minHeight: 32).contentTransition(
                                .numericText())
                        }.buttonStyle(.glass(.clear)).disabled(busy)
                    } else if catcher == nil, let last, asked == nil {
                        Button {
                            openLast(last)
                        } label: {
                            Photo(print: store.print(last)).frame(width: 48, height: 60).padding(4).background { Stock(.card) }
                                .rotationEffect(
                                    .degrees(2))
                        }.buttonStyle(Dips()).transition(.scale(scale: 0.4).combined(with: .opacity)).accessibilityLabel(
                            "The last photo you took")
                    } else {
                        Color.clear
                    }
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }.frame(height: 88).padding(.horizontal, 20)
        }
    }

    private func shoot() {
        guard canShoot else { return }
        // Taking another one is an answer too: the last one stays yours.
        settle(); withAnimation(.easeOut(duration: 0.15)) { asked = nil }
        busy = true; shut = true; Feel.play(.shutter)
        let by = catcher ?? store.data.name, mine = catcher != nil, me = mine ? store.data.name : event == nil ? Store.nobody : Event.night
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { shut = false }
        camera.shoot { img, file in
            guard let img, let s = store.add(img, who: me, by: by, ofMe: mine, event: mine ? nil : event?.id, jpeg: file) else {
                busy = false; failed = true; Feel.play(.no); return
            }
            if store.data.copies == true { UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil) }
            if !mine, !dark { store.set([s.id], .printed) }
            // The film winds on, and it feels exactly as long as it looks.
            wind = 0; Feel.play(calm ? .tick : .wind)
            withAnimation(calm ? .easeInOut(duration: 0.2) : .wind) { wind = 1 }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450)); busy = false
                if mine { try? await Task.sleep(for: .milliseconds(250)); develop([s]); return }
                last = store.data.shots.first { $0.id == s.id }; guard event == nil else { return }
                let a = Asked(shot: s.id) { if asked?.id == s.id { withAnimation(.easeIn(duration: 0.3)) { asked = nil } } }
                withAnimation(.spring(duration: 0.45, bounce: 0.18)) { asked = a }; Feel.play(.slide)
                if let aim { try? await Task.sleep(for: .milliseconds(420)); if asked?.id == a.id { a.give(aim, store) } }
            }
        }
    }
}

/// Exposed, and nothing to see yet.
struct Undeveloped: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.24, green: 0.15, blue: 0.09), Color(red: 0.13, green: 0.08, blue: 0.05)], startPoint: .topLeading,
            endPoint: .bottomTrailing)
    }
}

/// One photo, and what you've said about who's in it. Nothing leaves until a few seconds after you said so.
@MainActor @Observable final class Asked: Identifiable {
    nonisolated let id: UUID
    private(set) var given: [Friend] = []
    private(set) var waiting: String?
    @ObservationIgnored private var sent: [UUID] = []
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private let gone: () -> Void
    static let seconds = 4.0
    init(shot: UUID, gone: @escaping () -> Void) { id = shot; self.gone = gone }
    func give(_ f: Friend, _ store: Store) {
        guard !given.contains(f), let s = store.give(id, to: f) else { return }
        sent.append(s); given.append(f); waiting = nil; Feel.play(.send); tick(store)
    }
    func wait(for n: String, _ store: Store) {
        // The name of somebody who's here means them.
        if let f = store.friend(named: n) { give(f, store); return }
        store.wait(id, for: n); waiting = n; Feel.play(.stick); clock?.cancel()
    }
    func undo(_ store: Store) {
        clock?.cancel(); store.takeBack(sent); sent = []; given = []; waiting = nil; Feel.play(.peel)
    }
    func done(_ store: Store) { clock?.cancel(); store.sendHeld() }
    private func tick(_ store: Store) {
        clock?.cancel()
        clock = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.seconds)); guard !Task.isCancelled else { return }; store.sendHeld(); gone()
        }
    }
    func close(_ store: Store) { done(store); gone() }
}

/// "Who's this?" The print slides out, and the people it could be come up next to it. Tap one and the print flies to them.
struct WhosThis: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    let asked: Asked
    let dark: Bool
    /// Taken with the front camera, so you're in it.
    let flipped: Bool
    var someone: () -> Void
    @State private var up = false
    @State private var spots: [String: CGPoint] = [:]
    @State private var flier: Flier?
    @State private var landed: String?
    private struct Flier: Identifiable { let id = UUID(); var to: CGPoint; var gone = false }
    private let card = CGSize(width: 104, height: 132)

    var body: some View {
        let people = Array(store.closest.filter(\.reachable).prefix(24)), away = store.absent.map(\.name)
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 18) {
                photo.rotationEffect(.degrees(up ? -3 : 5)).offset(y: up ? 0 : 60).onGeometryChange(for: CGPoint.self) {
                    let r = $0.frame(in: .named("who")); return CGPoint(x: r.midX, y: r.midY)
                } action: {
                    spots["print"] = $0
                }
                words.frame(maxWidth: .infinity, minHeight: card.height, alignment: .bottomLeading)
            }.padding(.horizontal, 20)
            Sideways {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(people.enumerated()), id: \.element.id) { i, f in
                        let on = asked.given.contains(f)
                        Button {
                            guard !on else { return }; fly(to: f.id) { withAnimation(.settle) { asked.give(f, store) } }
                        } label: {
                            face(f.name, on: on, id: f.id) { FaceStamp(friend: f, size: 58) }
                        }.buttonStyle(Dips()).modifier(Rises(i: i, on: up)).accessibilityLabel(on ? "\(f.name), on its way" : f.name)
                    }
                    ForEach(Array(away.enumerated()), id: \.element) { i, n in
                        Button {
                            fly(to: "-" + n) { withAnimation(.settle) { asked.wait(for: n, store) } }
                        } label: {
                            face(n, on: asked.waiting == n, id: "-" + n) { FaceStamp(.letter(n), size: 58).opacity(0.75) }
                        }.buttonStyle(Dips()).modifier(Rises(i: people.count + i, on: up)).accessibilityLabel("\(n), not on Papped yet")
                    }
                    Button(action: someone) {
                        VStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 22, weight: .medium)).frame(width: 58, height: 70).background(
                                .white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                            Text("Someone\nelse").font(.fig(13)).multilineTextAlignment(.center).fixedSize()
                        }.frame(minWidth: 62)
                    }.buttonStyle(Dips()).modifier(Rises(i: people.count + away.count, on: up)).accessibilityLabel("Someone else")
                }.padding(.horizontal, 20).padding(.top, 6)
            }.scrollIndicators(.hidden).scrollClipDisabled().frame(height: 112)
        }
        .padding(.bottom, 10).foregroundStyle(.white)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.62), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom).frame(
                height: 380
            ).allowsHitTesting(false)
        }
        .overlay { if let f = flier, let s = spots["print"] { flying(f, from: s) } }
        .coordinateSpace(.named("who")).transition(.opacity)
        .onAppear {
            withAnimation(calm ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.22)) { up = true }
            #if DEBUG
                if Camera.isTest, Camera.testScreen == "ask2", let f = people.first { asked.give(f, store) }
                if Camera.isTest, Camera.testScreen == "ask3" { asked.wait(for: "Ishaan", store) }
            #endif
        }
    }
    @ViewBuilder private var picture: some View {
        if dark { Undeveloped() } else { Photo(print: Print(id: asked.id.uuidString, file: asked.id)) }
    }
    private var photo: some View {
        picture.frame(width: card.width, height: card.height).padding(6).padding(.bottom, 14).background {
            Stock(.card).shadow(color: .black.opacity(0.45), radius: 12, y: 8)
        }
    }
    private func face<V: View>(_ n: String, on: Bool, id: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 5) {
            v().rotationEffect(.degrees(landed == id ? -7 : 0)).scaleEffect(landed == id ? 1.12 : 1).overlay(alignment: .bottomTrailing) {
                if on {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.card).frame(
                        width: 22, height: 22
                    ).background(Color.flashRed, in: Circle()).offset(x: 5, y: 4).transition(.scale)
                }
            }
            Text(n).font(.fig(13)).lineLimit(1).frame(maxWidth: 66)
        }.frame(minWidth: 62).contentShape(Rectangle())
            .onGeometryChange(for: CGPoint.self) {
                let r = $0.frame(in: .named("who")); return CGPoint(x: r.midX, y: r.midY - 10)
            } action: {
                spots[id] = $0
            }
    }
    @ViewBuilder private var words: some View {
        if let n = asked.waiting {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(n) isn’t\nhere yet.").font(.fig(27)).tracking(-0.8).lineHeight(.multiple(factor: 0.98))
                Text("This will wait for them.").font(.fig(15, .regular)).opacity(0.85)
                HStack(spacing: 8) {
                    ShareLink(item: Invite.link(store), message: Text("I have a photo of you. It’s waiting on Papped.")) {
                        Text("Tell \(n)").font(.fig(15)).lineLimit(1).frame(minHeight: 28)
                    }.buttonStyle(.glass(.clear))
                    Button("Done") { asked.close(store) }.font(.fig(15)).buttonStyle(.glass(.clear))
                }
            }.transition(.opacity)
        } else if !asked.given.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("On its way to \(asked.given.map(\.name).formatted(.list(type: .and))).").font(.fig(24)).tracking(-0.7).lineLimit(3)
                    .minimumScaleFactor(0.7)
                Text(
                    dark
                        ? "Once you’ve developed it."
                        : asked.given.count == 1 ? "Nobody else sees it unless they keep it." : "Each of them decides who sees it."
                ).font(.fig(15, .regular)).opacity(0.85)
                Button("Undo") { withAnimation(.settle) { asked.undo(store) } }.font(.fig(15)).buttonStyle(.glass(.clear))
            }.transition(.opacity)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(flipped ? "Who’s in it\nwith you?" : "Who’s this?").font(.fig(32)).tracking(-1.2).lineHeight(.multiple(factor: 0.98))
                Text("It goes nowhere until you say.").font(.fig(15, .regular)).opacity(0.85)
                Button(flipped ? "Just me" : "Just mine") {
                    Feel.play(.shut); asked.close(store)
                }.font(.fig(15)).buttonStyle(.glass(.clear))
            }.transition(.opacity)
        }
    }
    private func flying(_ f: Flier, from s: CGPoint) -> some View {
        photo.rotationEffect(.degrees(f.gone ? 14 : -3)).scaleEffect(f.gone ? 0.24 : 1).opacity(f.gone ? 0.9 : 1).position(
            x: f.gone ? f.to.x : s.x, y: f.gone ? f.to.y : s.y
        ).allowsHitTesting(false).accessibilityHidden(true)
    }
    /// It leaves with a push and lands softly, and whoever caught it leans back a little.
    private func fly(to id: String, then: @escaping () -> Void) {
        guard !calm, let to = spots[id], to.x > -40 else { then(); return }
        let f = Flier(to: to); flier = f; then()
        DispatchQueue.main.async {
            withAnimation(.timingCurve(0.4, 0, 0.25, 1, duration: 0.42)) { flier?.gone = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard flier?.id == f.id else { return }; flier = nil; Feel.play(.drop)
            withAnimation(.spring(duration: 0.16)) { landed = id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { withAnimation(.spring(duration: 0.5, bounce: 0.5)) { landed = nil } }
        }
    }
}
/// One after another, a moment apart, each with a lighter touch than the last.
struct Rises: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let i: Int
    let on: Bool
    func body(content: Content) -> some View {
        content.offset(y: on || calm ? 0 : 46).opacity(on ? 1 : 0).animation(
            calm ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.3).delay(0.12 + Double(min(i, 7)) * 0.04), value: on
        ).onChange(of: on) { _, v in
            guard v, i < 6, !calm else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + Double(i) * 0.04) { Feel.patter(i) }
        }
    }
}
