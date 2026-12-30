import ARKit
import SwiftUI

/// Makes sure there's a real person in front of the phone, then takes the one photo of you that strangers can see.
///
/// It asks for a few movements in an order nobody can guess, while the depth camera checks the face isn't flat.
/// The photo is taken in the same unbroken look, so it can't be a picture of somebody else.
final class FaceCheck: NSObject, ObservableObject, ARSessionDelegate {
    enum Move: CaseIterable {
        case left, right, smile, blink
        var words: String {
            switch self {
            case .left: "Turn to\nyour left.";
            case .right: "Turn to\nyour right.";
            case .smile: "Smile.";
            case .blink: "Blink.\nBoth eyes."
            }
        }
    }
    enum State: Equatable { case looking, move(Int), hold, done, denied, missing }
    @Published private(set) var state = State.looking
    @Published private(set) var hint: String?
    @Published private(set) var portrait: UIImage?
    let session = ARSession()
    private(set) var moves: [Move] = []
    private var face: UUID?, began = 0.0, stepped = 0.0, rested = false, lastSeen = 0.0
    private var solid = 0, flat = 0, still = 0
    static var works: Bool { ARFaceTrackingConfiguration.isSupported }

    func start() {
        guard Self.works else { state = .missing; return }
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { [self] in
                guard ok else { state = .denied; return }
                session.delegate = self; let c = ARFaceTrackingConfiguration();
                c.maximumNumberOfTrackedFaces = min(2, ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces)
                if let f = ARFaceTrackingConfiguration.supportedVideoFormats.max(by: { $0.imageResolution.width < $1.imageResolution.width }
                ) {
                    c.videoFormat = f
                }
                c.isLightEstimationEnabled = false; restart(nil); session.run(c, options: [.resetTracking, .removeExistingAnchors])
            }
        }
    }
    func stop() { session.pause() }
    /// Any break starts it again, with a new order, so nobody can swap faces halfway.
    private func restart(_ why: String?) {
        moves = Array(Move.allCases.shuffled().prefix(3)); face = nil; solid = 0; flat = 0; still = 0; rested = false; hint = why;
        state = .looking
    }
    func session(_ s: ARSession, didFailWithError e: Error) { state = (e as? ARError)?.code == .cameraUnauthorized ? .denied : .missing }
    func sessionInterruptionEnded(_ s: ARSession) { restart("Let's start again.") }

    func session(_ s: ARSession, didUpdate f: ARFrame) {
        guard ![.done, .denied, .missing].contains(state) else { return }
        let seen = f.anchors.compactMap { $0 as? ARFaceAnchor }.filter(\.isTracked), t = f.timestamp
        if seen.count > 1 { restart("Just you, please."); return }
        guard let a = seen.first else {
            if state != .looking, t - lastSeen > 0.4 { restart("Keep your face in the frame.") }; return
        }
        lastSeen = t
        if state == .looking { face = a.identifier; began = t; stepped = t; rested = false; state = .move(0) }
        if a.identifier != face { restart("Keep your face in the frame."); return }
        if let r = Self.relief(f, a) { if r > 0.006 { solid += 1 } else { flat += 1 } }
        if flat > 20, flat > solid { restart("That looks like a picture. It has to be you."); return }

        let yaw = Self.yaw(f, a), b = a.blendShapes
        func v(_ k: ARFaceAnchor.BlendShapeLocation) -> Double { b[k]?.doubleValue ?? 0 }
        let smile = (v(.mouthSmileLeft) + v(.mouthSmileRight)) / 2, shut = min(v(.eyeBlinkLeft), v(.eyeBlinkRight)),
            rest = abs(yaw) < 0.2 && smile < 0.35 && shut < 0.4
        switch state {
        case .move(let n):
            // Every movement starts from looking straight ahead, so one long pose can't pass two.
            if rest { rested = true }; guard rested, t - stepped > 0.35 else { return }
            let ok: Bool
            switch moves[n] {
            case .left: ok = yaw > 0.42;
            case .right: ok = yaw < -0.42;
            case .smile: ok = smile > 0.55 && abs(yaw) < 0.35;
            case .blink: ok = shut > 0.65 && abs(yaw) < 0.35
            }
            if ok {
                rested = false; stepped = t; hint = nil; state = n + 1 < moves.count ? .move(n + 1) : .hold
            } else if t - stepped > 12 {
                restart("Take your time. Let's go again.")
            }
        case .hold:
            still = abs(yaw) < 0.12 && shut < 0.3 ? still + 1 : 0
            guard still > 14 else { return }
            guard solid > 15 else { if t - stepped > 5 { restart("Hold the phone a little further away.") }; return }
            guard let u = Self.photo(f, a) else { return }
            portrait = u; state = .done; session.pause()
        default: break
        }
    }

    /// How far the head is turned, seen from the camera. Positive is the person's own left.
    static func yaw(_ f: ARFrame, _ a: ARFaceAnchor) -> Double {
        let m = f.camera.viewMatrix(for: .portrait) * a.transform, z = m.columns.2; return Double(atan2(z.x, z.z))
    }
    private static func box(_ f: ARFrame, _ a: ARFaceAnchor, _ size: CGSize, _ o: UIInterfaceOrientation) -> CGRect {
        let p = stride(from: 0, to: a.geometry.vertices.count, by: 8).map { i in
            let w = a.transform * SIMD4(a.geometry.vertices[i], 1);
            return f.camera.projectPoint(SIMD3(w.x, w.y, w.z), orientation: o, viewportSize: size)
        }
        guard let x0 = p.map(\.x).min(), let x1 = p.map(\.x).max(), let y0 = p.map(\.y).min(), let y1 = p.map(\.y).max() else {
            return .zero
        }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
    /// How far the face is from being a flat sheet, in metres. A photo or a screen is flat at any angle; a nose isn't.
    static func relief(_ f: ARFrame, _ a: ARFaceAnchor) -> Double? {
        guard let d = f.capturedDepthData?.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32) else { return nil }
        let m = d.depthDataMap; CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), row = CVPixelBufferGetBytesPerRow(m)
        guard let base = CVPixelBufferGetBaseAddress(m) else { return nil }
        let r = box(f, a, CGSize(width: w, height: h), .landscapeRight).insetBy(dx: 2, dy: 2).intersection(
            CGRect(x: 0, y: 0, width: w, height: h))
        guard r.width > 20, r.height > 20 else { return nil }
        var p: [(Double, Double, Double)] = []
        for j in 0..<16 {
            for i in 0..<16 {
                let x = Int(r.minX + r.width * (Double(i) + 0.5) / 16), y = Int(r.minY + r.height * (Double(j) + 0.5) / 16)
                guard x >= 0, x < w, y >= 0, y < h else { continue }
                let z = Double(base.advanced(by: y * row).assumingMemoryBound(to: Float32.self)[x])
                if z.isFinite, z > 0.1, z < 1.2 { p.append((Double(i) - 7.5, Double(j) - 7.5, z)) }
            }
        }
        return p.count > 120 ? flatness(p) : nil
    }
    /// Fits the best flat plane and says how badly it fits.
    static func flatness(_ p: [(Double, Double, Double)]) -> Double {
        // Anything well behind the face, such as the wall, would make a photo look deep.
        let mid = p.map(\.2).sorted()[p.count / 2], q = p.filter { abs($0.2 - mid) < 0.12 }, n = Double(q.count);
        guard n > 60 else { return 0 }
        let mx = q.map(\.0).reduce(0, +) / n, my = q.map(\.1).reduce(0, +) / n, mz = q.map(\.2).reduce(0, +) / n
        var xx = 0.0, yy = 0.0, xy = 0.0, xz = 0.0, yz = 0.0
        for (x, y, z) in q { let a = x - mx, b = y - my, c = z - mz; xx += a * a; yy += b * b; xy += a * b; xz += a * c; yz += b * c }
        let det = xx * yy - xy * xy; guard abs(det) > 1e-9 else { return 0 }
        let a = (xz * yy - yz * xy) / det, b = (yz * xx - xz * xy) / det
        return
            (q.map {
                let e = $0.2 - mz - a * ($0.0 - mx) - b * ($0.1 - my); return e * e
            }.reduce(0, +) / n).squareRoot()
    }
    private static let ctx = CIContext()
    private static func photo(_ f: ARFrame, _ a: ARFaceAnchor) -> UIImage? {
        let i = CIImage(cvPixelBuffer: f.capturedImage).oriented(.right), s = i.extent.size, b = box(f, a, s, .portrait)
        guard b.width > 40 else { return nil }
        // Head and shoulders, four by five.
        let w = min(s.width, b.width * 2.3), h = min(s.height, w * 1.25), x = max(0, min(s.width - w, b.midX - w / 2)),
            y = max(0, min(s.height - h, b.midY - h * 0.45))
        let c = CGRect(x: x, y: s.height - y - h, width: w, height: h)
        return ctx.createCGImage(i, from: c).map { UIImage(cgImage: $0) }
    }
}

/// What the camera sees while it checks.
private struct Mirror: UIViewRepresentable {
    let session: ARSession
    func makeUIView(context: Context) -> ARSCNView {
        let v = ARSCNView(); v.session = session; v.automaticallyUpdatesLighting = false; v.rendersContinuously = true;
        v.backgroundColor = .black; return v
    }
    func updateUIView(_ v: ARSCNView, context: Context) {}
}

struct FaceCheckScreen: View {
    @Environment(\.screen) private var screen
    @Environment(\.openURL) private var openURL
    @StateObject private var check = FaceCheck()
    var done: (UIImage) -> Void
    var body: some View {
        let w = screen.size.width - 96, n = progress
        VStack(spacing: 0) {
            Text(title).font(.fig(46)).tracking(-1.9).lineSpacing(-8).multilineTextAlignment(.center).contentTransition(.opacity).frame(
                height: 104, alignment: .bottom
            )
            .animation(.easeInOut(duration: 0.3), value: title)
            ZStack {
                Color.film
                if let p = check.portrait {
                    Image(uiImage: p).resizable().scaledToFill()
                } else if Camera.isTest {
                    LinearGradient(colors: [Color(white: 0.32), Color(white: 0.1)], startPoint: .top, endPoint: .bottom)
                } else if check.state != .denied, check.state != .missing {
                    Mirror(session: check.session)
                }
            }.frame(width: w, height: w * 1.25).clipped().padding([.horizontal, .top], 10).padding(.bottom, 52).background(Color.card)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 16) {
                        ForEach(0..<4, id: \.self) { i in
                            Ring().stroke(Color.ink.opacity(0.25), lineWidth: 1.5).overlay { GreaseRing(on: i < n, width: 3.5) }.frame(
                                width: 24, height: 22)
                        }
                    }
                    .frame(height: 52)
                }
                .shadow(color: .ink.opacity(0.28), radius: 14, y: 9).rotationEffect(.degrees(-1.1)).padding(.top, 20)
            Text(note).font(.fig(17, .regular)).foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.horizontal, 30)
                .padding(.top, 22).frame(minHeight: 70, alignment: .top)
            if check.state == .denied {
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(
                    InkButton()
                ).padding(.horizontal, 40)
            }
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity)
            .onAppear { if !Camera.isTest { check.start() } }.onDisappear { check.stop() }
            .sensoryFeedback(.impact(weight: .medium), trigger: n)
            .onChange(of: check.portrait) { _, p in
                guard let p else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(1500)); done(p)
                }
            }
    }
    private var progress: Int {
        switch check.state {
        case .move(let i): i;
        case .hold: 3;
        case .done: 4;
        default: 0
        }
    }
    private var title: String {
        switch check.state {
        case .looking: "Look at\nthe camera.";
        case .move(let i): check.moves[i].words;
        case .hold: "Now look\nstraight at it.";
        case .done: "That's you.";
        case .denied: "Papped can't\nsee you.";
        case .missing: "Not on\nthis iPhone."
        }
    }
    private var note: String {
        switch check.state {
        case .denied: "Allow the camera in Settings, then come back.";
        case .missing: "The face check needs an iPhone with Face ID.";
        case .done: "This is the photo people see before you're friends.";
        default: check.hint ?? "This checks there's a real person here. It doesn't work out who you are, and the video isn't saved."
        }
    }
}
