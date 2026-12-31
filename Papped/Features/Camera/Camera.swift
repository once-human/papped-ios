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
    private var done: ((UIImage?, Data?) -> Void)?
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

    /// The photo, and the same photo as a file. Both are made off the main thread, so nothing on screen waits for them.
    func shoot(_ done: @escaping (UIImage?, Data?) -> Void) {
        shotMono = mono
        if Self.isTest {
            let n = ["hiding", "redcup", "trees", "hills", "shore", "thali"][testIndex % 6]; testIndex += 1
            done(UIImage(named: n).flatMap { Self.print($0, mono: shotMono) }, nil); return
        }
        guard status == .ready else { done(nil, nil); return }
        self.done = done
        let useFlash = flash
        queue.async { [self] in
            guard session.isRunning, output.connection(with: .video)?.isActive == true else {
                DispatchQueue.main.async {
                    self.done?(nil, nil); self.done = nil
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
        let file = img?.jpegData(compressionQuality: 0.88)
        DispatchQueue.main.async {
            self.done?(img, file); self.done = nil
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
        // Shadows come up first, so a dark face in a dark room is still a face.
        let l = CIFilter.highlightShadowAdjust(); l.inputImage = ci; l.shadowAmount = 0.22; l.highlightAmount = 0.94; l.radius = 6
        let c = CIFilter.colorControls(); c.inputImage = l.outputImage; c.contrast = mono ? 1.14 : 1.03; c.saturation = mono ? 0 : 0.97
        guard let out = c.outputImage?.cropped(to: ci.extent), let cg = context.createCGImage(out, from: ci.extent) else { return flat }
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
            ).padding(12).scaleEffect(c.isPressed ? 0.9 : 1).brightness(c.isPressed ? -0.1 : 0)
        }.frame(width: 88, height: 88).contentShape(Circle()).animation(.easeOut(duration: 0.12), value: c.isPressed)
            // The first half of the button. The second half is the photo.
            .feel(c.isPressed, on: .tick)
    }
}
