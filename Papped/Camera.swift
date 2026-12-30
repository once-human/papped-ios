import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI

final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    enum Status { case idle, ready, denied, unavailable }
    @Published var status = Status.idle
    @Published var flash = true
    @Published var mono = false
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
    static var testScreen: String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-go").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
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

    /// Back camera only. There is no way to turn it on yourself.
    private func configure() {
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let i = try? AVCaptureDeviceInput(device: d) else { return }
        session.beginConfiguration(); session.sessionPreset = .photo
        if session.canAddInput(i) { session.addInput(i) }
        if session.canAddOutput(output) { session.addOutput(output) }
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        session.commitConfiguration(); configured = !session.inputs.isEmpty && !session.outputs.isEmpty
    }

    func shoot(_ done: @escaping (UIImage?) -> Void) {
        shotMono = mono
        if Self.isTest {
            let n = ["meera", "kabir", "hands", "walk", "riyasun", "spread"][testIndex % 6]; testIndex += 1
            done(UIImage(named: n).flatMap { Self.print($0, mono: shotMono) }); return
        }
        guard status == .ready else { done(nil); return }
        self.done = done
        let useFlash = flash
        queue.async { [self] in
            guard session.isRunning, output.connection(with: .video)?.isActive == true else { DispatchQueue.main.async { self.done?(nil); self.done = nil }; return }
            let s = AVCapturePhotoSettings()
            if output.supportedFlashModes.contains(.on) { s.flashMode = useFlash ? .on : .off }
            output.capturePhoto(with: s, delegate: self)
        }
    }
    func photoOutput(_ o: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let mono = shotMono
        let img = photo.fileDataRepresentation().flatMap(UIImage.init(data:)).flatMap { Self.print($0, mono: mono) }
        DispatchQueue.main.async { self.done?(img); self.done = nil }
    }

    /// Crop to the frame, then a restrained film curve.
    static func print(_ src: UIImage, mono: Bool) -> UIImage? {
        let size = CGSize(width: 1200, height: 1527), k = max(size.width / src.size.width, size.height / src.size.height)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let flat = UIGraphicsImageRenderer(size: size, format: f).image { _ in
            let w = src.size.width * k, h = src.size.height * k
            src.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        guard let ci = CIImage(image: flat) else { return flat }
        let c = CIFilter.colorControls(); c.inputImage = ci; c.contrast = mono ? 1.22 : 1.09; c.saturation = mono ? 0 : 0.94; c.brightness = -0.01
        let v = CIFilter.vignette(); v.inputImage = c.outputImage; v.intensity = 0.55; v.radius = 1.8
        guard let out = v.outputImage, let cg = context.createCGImage(out, from: ci.extent) else { return flat }
        return UIImage(cgImage: cg)
    }
}

struct Preview: UIViewRepresentable {
    let session: AVCaptureSession
    final class V: UIView { override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self } }
    func makeUIView(context: Context) -> V {
        let v = V(), l = v.layer as! AVCaptureVideoPreviewLayer; l.session = session; l.videoGravity = .resizeAspectFill; v.backgroundColor = .black; return v
    }
    func updateUIView(_ v: V, context: Context) {}
}

struct CameraScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.openURL) private var openURL
    @ObservedObject var camera: Camera
    let top: CGFloat
    /// Set when a friend is holding your phone to catch you.
    var catcher: String?
    var develop: ([Shot]) -> Void
    var cancel: (() -> Void)?
    @State private var who = ""
    @State private var wind: CGFloat = 1
    @State private var shut = false
    @State private var busy = false
    @State private var adding = false
    @State private var newName = ""
    @State private var clicks = 0
    @State private var failed = false

    private var subject: String { catcher == nil ? (who.isEmpty ? store.names.first ?? "Someone" : who) : store.data.name }
    private var canShoot: Bool { !busy && camera.status == .ready && (catcher != nil || store.left > 0) }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = w * 1.2725
            Page {
                VStack(spacing: 0) {
                    Color.clear.frame(height: top)
                    VStack(spacing: 0) {
                        Holes(phase: -wind * (w + 12)).padding(.vertical, 4)
                        ZStack {
                            finder.frame(width: w, height: h).offset(x: (1 - wind) * (w + 12))
                            exposed.frame(width: w, height: h).offset(x: -wind * (w + 12))
                            Color.black.opacity(shut ? 1 : 0)
                        }.frame(width: w, height: h).clipped()
                        Holes(phase: -wind * (w + 12)).padding(.vertical, 4)
                    }.background(Color.film)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity).background(Color(red: 0.07, green: 0.06, blue: 0.055))
            } glass: {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        if let cancel { Button("Not now", action: cancel).buttonStyle(.glass) }
                        Spacer()
                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                Button { camera.mono.toggle() } label: { Text(camera.mono ? "B&W" : "Colour").frame(minWidth: 52, minHeight: 28) }.accessibilityLabel(camera.mono ? "Black and white film" : "Colour film")
                                Button { camera.flash.toggle() } label: { Image(systemName: camera.flash ? "bolt.fill" : "bolt.slash").contentTransition(.symbolEffect(.replace)).frame(minWidth: 28, minHeight: 28) }.accessibilityLabel(camera.flash ? "Flash on" : "Flash off")
                            }.buttonStyle(.glass)
                        }
                    }.font(.fig(15)).padding(.horizontal, 16).padding(.top, top + 38)
                    Spacer()
                    controls.padding(.bottom, catcher == nil ? 100 : 44)
                }.foregroundStyle(.white)
            }
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: clicks)
        .alert("Who's in front of you?", isPresented: $adding) {
            TextField("Their name", text: $newName)
            Button("Add") {
                let n = newName.trimmingCharacters(in: .whitespaces); newName = ""
                if !n.isEmpty { if !store.data.crew.contains(n) { store.data.crew.append(n) }; who = n }
            }
            Button("Cancel", role: .cancel) { newName = "" }
        } message: { Text("Friend, cousin, someone you just met. If they're here, they count.") }
        .alert("That one didn't come out", isPresented: $failed) { Button("Try again") {} } message: { Text("The camera wasn't available. It can't run while you're using iPhone Mirroring.") }
    }

    @ViewBuilder private var finder: some View {
        switch camera.status {
        case .denied:
            VStack(spacing: 16) {
                Text("Papped can't see anyone.").font(.fig(28))
                Text("Allow the camera in Settings.").font(.fig(17, .regular))
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.glass)
            }.foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.film)
        case .unavailable: Text("No camera here.").font(.fig(24)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.film)
        default:
            if Camera.isTest { Image("meera").resizable().scaledToFill() } else { Preview(session: camera.session).saturation(camera.mono ? 0 : 1).accessibilityLabel("Viewfinder") }
        }
    }
    private var exposed: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: [Color(red: 0.24, green: 0.15, blue: 0.09), Color(red: 0.13, green: 0.08, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Text("\(max(1, store.roll.count))").font(.fig(17)).foregroundStyle(Color(red: 0.95, green: 0.64, blue: 0.3)).padding(16)
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            if let catcher {
                Text("\(catcher), catch \(store.data.name).").font(.fig(26)).multilineTextAlignment(.center).padding(.horizontal, 24)
            } else {
                ScrollView(.horizontal) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(store.names, id: \.self) { n in
                                Button { withAnimation(.settle) { who = n } } label: { Text(n).font(.fig(17)).foregroundStyle(n == subject ? Color.ink : .white).padding(.horizontal, 17).frame(minHeight: 44) }
                                    .glassEffect(n == subject ? .regular.tint(.paper).interactive() : .regular.interactive(), in: .capsule).accessibilityAddTraits(n == subject ? .isSelected : [])
                            }
                            Button { adding = true } label: { HStack(spacing: 6) { Image(systemName: "plus"); if store.names.isEmpty { Text("Who's this?").font(.fig(17)) } }.padding(.horizontal, store.names.isEmpty ? 16 : 0).frame(minWidth: 44, minHeight: 44) }.glassEffect(.regular.interactive(), in: .capsule).accessibilityLabel("Add someone")
                        }.padding(.horizontal, 16)
                    }
                }.scrollIndicators(.hidden).scrollClipDisabled().buttonStyle(.plain)
            }
            HStack {
                Group {
                    if catcher == nil {
                        HStack(spacing: 7) { Text("\(store.left)").font(.fig(30)).contentTransition(.numericText(countsDown: true)).monospacedDigit(); Text("left\ntoday").font(.fig(13, .regular)).lineSpacing(-1) }.accessibilityElement(children: .combine)
                    } else { Color.clear }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button(action: shoot) {
                    Circle().fill(RadialGradient(colors: [Color(red: 0.95, green: 0.33, blue: 0.25), .flashRed], center: .init(x: 0.4, y: 0.3), startRadius: 0, endRadius: 46)).padding(9).frame(width: 84, height: 84)
                }.buttonStyle(.plain).glassEffect(.clear.interactive(), in: .circle).opacity(canShoot || busy ? 1 : 0.45).disabled(!canShoot).accessibilityLabel("Pap \(subject)")
                Group {
                    if catcher == nil, !store.roll.isEmpty {
                        Button { develop(store.roll) } label: { Text("Develop \(store.roll.count)").font(.fig(15)).lineLimit(1).fixedSize().frame(minHeight: 30).contentTransition(.numericText()) }.buttonStyle(.glass).disabled(busy)
                    } else { Color.clear }
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }.frame(height: 84).padding(.horizontal, 18)
        }
    }

    private func shoot() {
        guard canShoot else { return }
        busy = true; shut = true
        let name = subject, by = catcher ?? store.data.name, mine = catcher != nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { shut = false }
        camera.shoot { img in
            guard let img, let s = withAnimation(.settle, { store.add(img, who: name, by: by, ofMe: mine) }) else { busy = false; failed = true; return }
            // The frame isn't shown. It winds on, still undeveloped.
            wind = 0
            withAnimation(calm ? .easeInOut(duration: 0.2) : .wind) { wind = 1 }
            Task { @MainActor in
                for i in 0..<9 { try? await Task.sleep(for: .milliseconds(55 + i * 9)); clicks += 1 }
                try? await Task.sleep(for: .milliseconds(320)); busy = false
                if mine { develop([s]) }
            }
        }
    }
}
