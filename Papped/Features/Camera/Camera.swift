import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The capture session. All hardware work stays on its own queue; published values change on the main thread.
final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    enum Status { case idle, ready, denied, unavailable }
    @Published var status = Status.idle
    @Published var flash = true
    @Published private(set) var front = false
    @Published var mono = false
    /// As people say it: 0.5, 1, 2.
    @Published var zoom = 1.0
    @Published var lenses = isTest ? [0.5, 1, 2] : [1, 2]
    private var one: CGFloat = 1
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "papped.camera")
    private var configured = false
    private var done: ((UIImage?) -> Void)?
    private var shotMono = false
    static let context = CIContext()
    static var isTest: Bool {
        #if DEBUG
            ProcessInfo.processInfo.arguments.contains("-testshots")
        #else
            false
        #endif
    }
    static var testScreen: String? = {
        let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-go").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
    }()
    private var testIndex = 0

    func start() {
        if Self.isTest { status = .ready; return }
        Task { @MainActor in
            guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
            queue.async { [self] in
                if !configured { configure() }
                if configured, !session.isRunning { session.startRunning() }
                let ok = configured
                DispatchQueue.main.async { self.status = ok ? .ready : .unavailable }
            }
        }
    }
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }

    /// Turns it round, for photos with you in them.
    func turn(_ to: Bool) {
        guard to != front else { return }; front = to; zoom = 1
        queue.async { [self] in
            guard configured else { return }
            session.beginConfiguration(); session.inputs.forEach(session.removeInput); plug(to); session.commitConfiguration()
        }
    }
    private func configure() {
        session.beginConfiguration(); session.sessionPreset = .photo
        if session.canAddOutput(output) { session.addOutput(output) }
        plug(front); session.commitConfiguration(); configured = !session.inputs.isEmpty && !session.outputs.isEmpty
    }
    private func plug(_ front: Bool) {
        guard
            let d = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera], mediaType: .video,
                position: front ? .front : .back
            ).devices.first, let i = try? AVCaptureDeviceInput(device: d)
        else { return }
        if session.canAddInput(i) { session.addInput(i) }
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        one = 1 / d.displayVideoZoomFactorMultiplier
        if (try? d.lockForConfiguration()) != nil { d.videoZoomFactor = one; d.unlockForConfiguration() }
        let l = Self.lenses(d); DispatchQueue.main.async { self.lenses = l }
    }

    /// The lenses this iPhone really has, as people say them: .5, 1, 2 on most, with 3, 4 or 5 on a Pro.
    private static func lenses(_ d: AVCaptureDevice) -> [Double] {
        let native =
            [d.minAvailableVideoZoomFactor] + d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            + d.activeFormat.secondaryNativeResolutionZoomFactors
        let said = native.map { (Double($0 * d.displayVideoZoomFactorMultiplier) * 10).rounded() / 10 }
        return Set(said + [1, 2]).filter { $0 >= 0.5 }.sorted()
    }

    func zoom(_ z: Double, smooth: Bool = true) {
        let z = min(max(6, (lenses.last ?? 2) * 3), max(lenses.first ?? 1, z)); zoom = z
        queue.async { [self] in
            guard let d = (session.inputs.first as? AVCaptureDeviceInput)?.device, (try? d.lockForConfiguration()) != nil else { return }
            let f = min(d.maxAvailableVideoZoomFactor, max(d.minAvailableVideoZoomFactor, z * one))
            if smooth { d.ramp(toVideoZoomFactor: f, withRate: 5) } else { d.videoZoomFactor = f }
            d.unlockForConfiguration()
        }
    }
    /// Pull focus on whoever is in the middle, or wherever you tap.
    func focus(_ p: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        queue.async { [self] in
            guard let d = (session.inputs.first as? AVCaptureDeviceInput)?.device, (try? d.lockForConfiguration()) != nil else { return }
            if d.isFocusPointOfInterestSupported {
                d.focusPointOfInterest = p; if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            }
            if d.isExposurePointOfInterestSupported {
                d.exposurePointOfInterest = p;
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            }
            d.unlockForConfiguration()
        }
    }

    func shoot(_ done: @escaping (UIImage?) -> Void) {
        shotMono = mono
        if Self.isTest {
            let n = ["hiding", "redcup", "trees", "hills", "shore", "thali"][testIndex % 6]; testIndex += 1
            done(UIImage(named: n).flatMap { Self.print($0, mono: shotMono) }); return
        }
        guard status == .ready else { done(nil); return }
        self.done = done
        let useFlash = flash
        queue.async { [self] in
            guard session.isRunning, output.connection(with: .video)?.isActive == true else {
                DispatchQueue.main.async {
                    self.done?(nil); self.done = nil
                }; return
            }
            let s = AVCapturePhotoSettings()
            if output.supportedFlashModes.contains(.on) { s.flashMode = useFlash ? .on : .off }
            output.capturePhoto(with: s, delegate: self)
        }
    }
    func photoOutput(_ o: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let mono = shotMono
        let img = photo.fileDataRepresentation().flatMap(UIImage.init(data:)).flatMap { Self.print($0, mono: mono) }
        DispatchQueue.main.async {
            self.done?(img); self.done = nil
        }
    }

    /// Crop to the frame, then a restrained film curve.
    static func print(_ src: UIImage, mono: Bool) -> UIImage? {
        let size = CGSize(width: 1800, height: 2290), k = max(size.width / src.size.width, size.height / src.size.height)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let flat = UIGraphicsImageRenderer(size: size, format: f).image { _ in
            let w = src.size.width * k, h = src.size.height * k
            src.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        guard let ci = CIImage(image: flat) else { return flat }
        let c = CIFilter.colorControls(); c.inputImage = ci; c.contrast = mono ? 1.22 : 1.09; c.saturation = mono ? 0 : 0.94;
        c.brightness = -0.01
        let v = CIFilter.vignette(); v.inputImage = c.outputImage; v.intensity = 0.55; v.radius = 1.8
        guard let out = v.outputImage, let cg = context.createCGImage(out, from: ci.extent) else { return flat }
        return UIImage(cgImage: cg)
    }
}

/// The live picture.
struct Preview: UIViewRepresentable {
    let session: AVCaptureSession
    final class V: UIView { override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self } }
    func makeUIView(context: Context) -> V {
        let v = V(), l = v.layer as! AVCaptureVideoPreviewLayer; l.session = session; l.videoGravity = .resizeAspectFill;
        v.backgroundColor = .black; return v
    }
    func updateUIView(_ v: V, context: Context) {}
}

/// Frame lines, as in a rangefinder.
struct Corners: Shape {
    var arm: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        for (x, y, dx, dy) in [
            (r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0),
        ] { p.move(to: .init(x: x + dx * arm, y: y)); p.addLine(to: .init(x: x, y: y)); p.addLine(to: .init(x: x, y: y + dy * arm)) }
        return p
    }
}
/// Machined, like the ring on an old lens.
struct Metal: View {
    var body: some View {
        Circle().fill(
            AngularGradient(colors: [0.93, 0.55, 0.86, 0.48, 0.92, 0.6, 0.82, 0.5, 0.93].map { Color(white: $0) }, center: .center)
        ).overlay(Circle().stroke(.black.opacity(0.45), lineWidth: 1))
    }
}
/// The red button.
struct Shutter: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        ZStack {
            Metal().shadow(color: .black.opacity(0.6), radius: 7, y: 4)
            Circle().fill(Color(white: 0.08)).padding(9)
            Circle().fill(
                RadialGradient(
                    colors: [Color(red: 0.98, green: 0.36, blue: 0.27), .flashRed, Color(red: 0.62, green: 0.08, blue: 0.05)],
                    center: .init(x: 0.42, y: 0.32), startRadius: 0, endRadius: 52)
            ).padding(12).scaleEffect(c.isPressed ? 0.93 : 1).brightness(c.isPressed ? -0.08 : 0)
        }.frame(width: 88, height: 88).contentShape(Circle()).animation(.easeOut(duration: 0.12), value: c.isPressed)
    }
}

/// The viewfinder, the people you might be after, and the shutter.
struct CameraScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.openURL) private var openURL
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
    @State private var who: String?
    @State private var lens = 0.0
    @State private var open = false
    @State private var from: Double?
    @State private var at = CGPoint(x: 0.5, y: 0.42)
    @State private var wind: CGFloat = 1
    @State private var shut = false
    @State private var busy = false
    @State private var adding = false
    @State private var newName = ""
    @State private var failed = false
    @Namespace private var lit

    private var subject: String {
        camera.front && catcher == nil ? store.data.name : catcher == nil ? who ?? names.first ?? "Someone" : store.data.name
    }
    private var names: [String] { (event == nil ? [] : [Event.night]) + store.names }
    private var roll: [Shot] { event == nil ? store.roll : store.roll.filter { $0.event == event?.id } }
    private var plain: Bool { catcher == nil && event == nil }
    private var canShoot: Bool { !busy && camera.status == .ready }

    var body: some View {
        let w = screen.size.width, h = w * 1.2725, foot = plain ? Root.peek(screen) + 8 : max(20, screen.bottom + 4)
        // The film starts just under the clock. A little room, then the names and the shutter. Whatever is left goes at the very bottom.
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
                    Button(action: cancel) { Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28) }.buttonStyle(.glass(.clear))
                        .accessibilityLabel("Close the camera")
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
                Spacer().frame(height: h - 120); lenses
                Spacer(minLength: 0)
                controls
                if catcher == nil, let event {
                    Text("at \(event.title)").font(.pen(27))
                        .foregroundStyle(Color.envelope).lineLimit(
                            1
                        ).minimumScaleFactor(0.7).padding(.horizontal, 24)
                }
                Color.clear.frame(height: foot + rest)
            }.frame(width: w, height: screen.size.height).foregroundStyle(.white).physical()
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
            if who == nil { who = event != nil ? Event.night : store.lookouts.last(where: store.names.contains) ?? store.names.first }
        }
        .onChange(of: camera.status, initial: true) { _, s in
            if s != .idle { withAnimation(.easeInOut(duration: 0.9).delay(0.15)) { open = true } }
        }
        .onChange(of: who) { _, _ in
            camera.focus(); at = CGPoint(x: 0.5, y: 0.42); aim()
        }
        .feel(.tick, who).feel(.press, camera.front).feel(.tick, camera.mono).feel(camera.flash, on: .focus, off: .tick)
        .onChange(of: camera.zoom) { a, b in
            // A firm stop at each lens, and light clicks between them.
            if camera.lenses.contains(where: { ($0 - a) * ($0 - b) <= 0 && $0 != a }) {
                Feel.play(.focus)
            } else if Int(a * 10) != Int(b * 10) {
                Feel.notch(0.1)
            }
        }
        .alert("Who's in front of you?", isPresented: $adding) {
            TextField("Their name", text: $newName)
            Button("Add") {
                let n = newName.trimmed; newName = "";
                if !n.isEmpty { if !store.names.contains(n) { store.data.crew.append(n) }; withAnimation(.settle) { who = n } }
            }
            Button("Cancel", role: .cancel) { newName = "" }
        } message: {
            Text("Friend, cousin, someone you just met. If they're here, they count.")
        }
        .alert("That one didn't come out", isPresented: $failed) {
            Button("Try again") {}
        } message: {
            Text("The camera wasn't available. It can't run while you're using iPhone Mirroring.")
        }
    }
    private func look(at p: CGPoint) { Feel.play(.focus); at = p; camera.focus(CGPoint(x: p.y, y: 1 - p.x)); aim() }
    /// Only the brackets move. The picture itself stays clear.
    private func aim() { guard !calm else { return }; lens = 1; withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.7)) { lens = 0 } }

    private func frameLines(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            Corners(arm: 38).stroke(.white.opacity(0.92), lineWidth: 2).padding(.horizontal, 24).padding(.top, 78).padding(.bottom, 24)
            Corners(arm: 18).stroke(.white, lineWidth: 2).frame(width: 76, height: 76).scaleEffect(1 + lens * 0.55).opacity(1 - lens * 0.4)
                .position(x: at.x * w, y: at.y * h).animation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.5), value: at)
        }.allowsHitTesting(false)
    }
    @ViewBuilder private var finder: some View {
        switch camera.status {
        case .denied:
            VStack(spacing: 16) {
                Text("Papped can't see anyone.").font(.fig(28)); Text("Allow the camera in Settings.").font(.fig(17, .regular))
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(
                    .glass(.clear))
            }.foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background { Stock(.film) }
        case .unavailable:
            Text("No camera here.").font(.fig(24)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background
            { Stock(.film) }
        default:
            if Camera.isTest {
                Photo(print: Print(id: "t", asset: ["Kabir": "redcup", "Aisha": "trees"][subject] ?? "hiding"))
            } else {
                Preview(session: camera.session).saturation(camera.mono ? 0 : 1).accessibilityLabel("Viewfinder")
            }
        }
    }
    private var exposed: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(
                colors: [Color(red: 0.24, green: 0.15, blue: 0.09), Color(red: 0.13, green: 0.08, blue: 0.05)], startPoint: .topLeading,
                endPoint: .bottomTrailing)
            Text("\(max(1, store.roll.count))").font(.fig(17)).foregroundStyle(Color(red: 0.95, green: 0.64, blue: 0.3)).padding(16)
        }
    }
    /// Whoever is lit is who you're after.
    private var dial: some View {
        ScrollViewReader { proxy in
            Sideways {
                HStack(spacing: 4) {
                    ForEach(names, id: \.self) { n in
                        Button {
                            withAnimation(.settle) { who = n }
                        } label: {
                            Text(n).font(.fig(18)).lineLimit(1).foregroundStyle(n == who ? Color.ink : .white).padding(.horizontal, 18)
                                .frame(minHeight: 44).background {
                                    if n == who { Capsule().fill(Color.paper).matchedGeometryEffect(id: "lit", in: lit) }
                                }.contentShape(Capsule())
                        }
                        .buttonStyle(.plain).id(n).accessibilityAddTraits(n == who ? .isSelected : [])
                    }
                    Button {
                        adding = true
                    } label: {
                        Image(systemName: "plus").frame(width: 44, height: 44)
                    }.buttonStyle(.plain).glassEffect(.clear.interactive(), in: .circle).accessibilityLabel("Add someone")
                }.padding(.horizontal, 16).frame(minWidth: screen.size.width)
            }.scrollIndicators(.hidden).frame(height: 44)
                .onChange(of: who) { _, n in withAnimation(.settle) { proxy.scrollTo(n, anchor: .center) } }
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
                        ).monospacedDigit().foregroundStyle(on ? Color.envelope : .white).frame(width: 42, height: 38).contentShape(
                            Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("\(z.formatted()) times zoom")
            }
        }.padding(.horizontal, 4).glassEffect(.clear, in: .capsule)
    }
    private var controls: some View {
        VStack(spacing: 4) {
            if let catcher {
                Text("\(catcher), catch \(store.data.name).").font(.fig(26)).multilineTextAlignment(.center).padding(.horizontal, 24).frame(
                    minHeight: 44)
            } else if camera.front {
                Text("You're in this one.").font(.pen(34)).frame(minHeight: 44)
            } else if names.isEmpty {
                Button {
                    adding = true
                } label: {
                    Text("Who's in front of you?").font(.fig(17)).frame(minHeight: 32)
                }.buttonStyle(.glass(.clear))
            } else {
                dial
            }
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
                Button(camera.front ? "Take it" : "Pap \(subject)", action: shoot).buttonStyle(Shutter()).opacity(
                    canShoot || busy ? 1 : 0.45
                ).disabled(!canShoot)
                Group {
                    if catcher == nil, !roll.isEmpty {
                        Button {
                            develop(Array(roll.prefix(Store.perRoll)))
                        } label: {
                            Text("Develop \(roll.count)").font(.fig(15)).lineLimit(1).fixedSize().frame(minHeight: 32).contentTransition(
                                .numericText())
                        }.buttonStyle(.glass(.clear)).disabled(busy)
                    } else if catcher == nil, let last {
                        Button {
                            openLast(last)
                        } label: {
                            Photo(print: store.print(last)).frame(width: 48, height: 60).padding(4).background { Stock(.card) }
                                .rotationEffect(
                                    .degrees(2))
                        }.buttonStyle(.plain).transition(.opacity).accessibilityLabel("The last photo you took")
                    } else {
                        Color.clear
                    }
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }.frame(height: 88).padding(.horizontal, 20)
        }
    }

    private func shoot() {
        guard canShoot else { return }
        busy = true; shut = true; Feel.play(.shutter)
        let name = subject, by = catcher ?? store.data.name, mine = catcher != nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { shut = false }
        camera.shoot { img in
            guard let img, let s = withAnimation(.settle, { store.add(img, who: name, by: by, ofMe: mine, event: mine ? nil : event?.id) })
            else {
                busy = false; failed = true; Feel.play(.no); return
            }
            // The frame isn't shown. It winds on, still undeveloped.
            wind = 0
            withAnimation(calm ? .easeInOut(duration: 0.2) : .wind) { wind = 1 }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(820))
                try? await Task.sleep(for: .milliseconds(320)); busy = false
                if store.data.copies == true { UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil) }
                // Developing is optional: people who find it slow can print as they go.
                if store.data.quick == true, !mine {
                    store.set([s.id], .printed); store.queue([s.id]);
                    withAnimation(.easeInOut(duration: 0.5)) { last = store.data.shots.first { $0.id == s.id } }
                }
                if mine { develop([s]) }
            }
        }
    }
}
