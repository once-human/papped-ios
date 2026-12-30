import ARKit
import SwiftUI

/// What a face is doing right now. Angles are in radians, everything else runs from 0 to 1.
struct Look { var yaw = 0.0, pitch = 0.0, roll = 0.0, smile = 0.0, shut = 0.0, brows = 0.0, open = 0.0, tongue = 0.0 }

/// The movements to ask for, in an order nobody can guess, and whether they happened the way a living person would do them.
///
/// It knows nothing about cameras, so it can be tested with made-up faces.
struct FaceQuiz {
    enum Move: CaseIterable {
        case left, right, up, down, tilt, smile, blink, brows, open, tongue
        var turns: Bool { [.left, .right, .up, .down, .tilt].contains(self) }
        var words: String {
            switch self {
            case .left: "Turn to\nyour left.";
            case .right: "Turn to\nyour right.";
            case .up: "Chin up.";
            case .down: "Chin down.";
            case .tilt: "Tilt\nyour head.";
            case .smile: "Smile.";
            case .blink: "Blink.\nBoth eyes.";
            case .brows: "Raise your\neyebrows.";
            case .open: "Open\nyour mouth.";
            case .tongue: "Tongue out."
            }
        }
    }
    enum Step: Equatable {
        case one(Move), both(Move, Move), light
        var words: String {
            switch self {
            case .one(let m): m.words
            case .both(let a, let b):
                (a == .left ? "Look left" : "Look right")
                    + (b == .smile ? "\nand smile." : b == .open ? ",\nmouth open." : ",\neyebrows up.")
            case .light: "Hold still\nfor the lights."
            }
        }
    }
    enum Event: Equatable { case wait, passed, swapped, jumped, wrong, slow, finished }
    private(set) var steps: [Step]
    private(set) var at = 0
    private var calm = Look(), calmed = 0, last: (Look, Double)?, since: Double?, rested = false, swaps = 0, strikes = 0, struck = false

    /// Quick is for somebody who has already done the whole thing and only wants a new picture. Nothing is asked, but they have to be solid,
    /// and the same person.
    init(quick: Bool = false) {
        if quick { steps = []; return }
        let side: [Move] = Bool.random() ? [.left, .right] : [.right, .left],
            faces: [Move] = [.smile, .blink, .brows, .open, .tongue].shuffled()
        let pair = [Move.smile, .open, .brows].filter { !faces.prefix(2).contains($0) }.randomElement() ?? .smile
        var s: [Step] = [.one(side[0]), .one([.up, .down, .tilt].randomElement()!), .one(faces[0]), .one(faces[1])].shuffled()
        s.insert(.light, at: 2); s.insert(.both(side[1], pair), at: Int.random(in: 3...5)); steps = s
    }
    var step: Step? { at < steps.count ? steps[at] : nil }
    /// The lights didn't show on their face, which happens outdoors. That isn't proof of anything, so they do one more movement.
    mutating func lit(_ seen: Bool, _ t: Double) {
        guard step == .light else { return }; if !seen, let m = spare() { steps.append(.one(m)) }; next(t)
    }
    private func spare() -> Move? {
        let used = steps.flatMap { s -> [Move] in
            if case .one(let m) = s { return [m] }; if case .both(let a, let b) = s { return [a, b] }; return []
        }
        return Move.allCases.filter { !used.contains($0) }.randomElement()
    }
    private mutating func next(_ t: Double) { at += 1; since = t; rested = false; struck = false }

    mutating func see(_ l: Look, _ t: Double) -> Event {
        guard let step else { return .finished }
        // Learns their resting face first, because nobody's is the same and phones are held at all sorts of angles.
        if calmed < 12 {
            guard abs(l.yaw) < 0.3, l.open < 0.3, l.shut < 0.6 else { return .wait }
            let n = Double(calmed); func mean(_ a: Double, _ b: Double) -> Double { (a * n + b) / (n + 1) }
            calm = Look(
                yaw: mean(calm.yaw, l.yaw), pitch: mean(calm.pitch, l.pitch), roll: mean(calm.roll, l.roll),
                smile: mean(calm.smile, l.smile),
                shut: mean(calm.shut, l.shut), brows: mean(calm.brows, l.brows), open: mean(calm.open, l.open),
                tongue: mean(calm.tongue, l.tongue))
            calmed += 1; last = (l, t); since = t; return .wait
        }
        // A head can't jump. A recording that's been cut together can.
        if let (p, w) = last, t - w < 0.1, abs(l.yaw - p.yaw) > 0.5 || abs(l.pitch - p.pitch) > 0.45 || abs(l.roll - p.roll) > 0.5 {
            return .jumped
        }
        last = (l, t); if step == .light { return .wait }
        if atRest(l) { rested = true; struck = false }
        guard rested, let s = since, t - s > 0.3 else { return waited(t) }
        let ok: Bool, asked: [Move]
        switch step {
        case .one(let m): ok = doing(m, l); asked = [m]
        case .both(let a, let b): ok = doing(a, l, 0.78) && doing(b, l, 0.8); asked = [a, b]
        case .light: return .wait
        }
        if ok { next(t); return self.step == nil ? .finished : .passed }
        // A recording of somebody else's check turns the wrong way. Once is a mistake, three times isn't.
        if !struck, let w = Move.allCases.first(where: { $0.turns && doing($0, l) }), !asked.contains(w) {
            struck = true; strikes += 1; if strikes >= 3 { return .wrong }
        }
        return waited(t)
    }
    /// Some people can't do some movements, so after a while they get a different one.
    private mutating func waited(_ t: Double) -> Event {
        guard let s = since, t - s > 7 else { return .wait }
        guard swaps < 3, let m = spare() else { return .slow }
        swaps += 1; steps[at] = .one(m); since = t; rested = false; struck = false; return .swapped
    }
    private func atRest(_ l: Look) -> Bool {
        abs(l.yaw - calm.yaw) < 0.18 && abs(l.pitch - calm.pitch) < 0.16 && abs(l.roll - calm.roll) < 0.16 && l.smile < calm.smile + 0.2
            && l.shut < calm.shut + 0.3 && l.brows < calm.brows + 0.2 && l.open < calm.open + 0.15 && l.tongue < 0.2
    }
    private func doing(_ m: Move, _ l: Look, _ k: Double = 1) -> Bool {
        let yaw = l.yaw - calm.yaw, pitch = l.pitch - calm.pitch, ahead = k < 1 || abs(yaw) < 0.3
        switch m {
        case .left: return yaw > 0.42 * k
        case .right: return yaw < -0.42 * k
        case .up: return pitch > 0.25
        case .down: return pitch < -0.25
        case .tilt: return abs(l.roll - calm.roll) > 0.28 && abs(yaw) < 0.35
        case .smile: return ahead && l.smile > max(0.45, calm.smile + 0.25) * k
        case .blink: return ahead && l.shut > max(0.6, calm.shut + 0.3)
        case .brows: return ahead && l.brows > max(0.4, calm.brows + 0.25) * k
        case .open: return ahead && l.open > 0.45 * k
        case .tongue: return ahead && l.tongue > 0.4
        }
    }
}

/// The phone's own screen, used as a coloured lamp. A real face in front of it changes colour in the same order.
struct Lamp {
    static let colours: [SIMD3<Double>] = [.init(1, 0.32, 0.28), .init(0.3, 0.95, 0.4), .init(0.3, 0.45, 1), .init(1, 0.88, 0.25)]
    let order: [Int] = Array(0..<4).shuffled()
    /// Never faster than two changes a second, which is under the limit for people sensitive to flashing.
    static let each = 0.55
    private var sums = Array(repeating: SIMD3<Double>.zero, count: 4), counts = Array(repeating: 0, count: 4)
    init() {}
    mutating func see(_ c: SIMD3<Double>, at n: Int) { guard (0..<4).contains(n) else { return }; sums[n] += c; counts[n] += 1 }
    var worked: Bool {
        guard counts.allSatisfy({ $0 > 1 }) else { return false }
        return Self.match(order.map { Self.colours[$0] }, zip(sums, counts).map { $0 / Double($1) })
    }
    /// Whether the face followed the lamp. Only the balance of colours counts, not how bright it was.
    static func match(_ shown: [SIMD3<Double>], _ seen: [SIMD3<Double>]) -> Bool {
        func tint(_ c: [SIMD3<Double>]) -> [Double] {
            let t = c.map { v in
                let s = max(0.001, v.x + v.y + v.z); return (v.x / s, v.z / s)
            }
            let a = t.map(\.0).reduce(0, +) / Double(t.count), b = t.map(\.1).reduce(0, +) / Double(t.count)
            return t.flatMap { [$0.0 - a, $0.1 - b] }
        }
        let a = tint(shown), b = tint(seen), aa = a.map { $0 * $0 }.reduce(0, +), bb = b.map { $0 * $0 }.reduce(0, +)
        guard (bb / Double(b.count)).squareRoot() > 0.003 else { return false }
        return zip(a, b).map(*).reduce(0, +) / (aa * bb).squareRoot() > 0.6
    }
}

/// Makes sure there's a real person in front of the phone, then takes their live photo and films their moving picture.
///
/// It asks for movements in an order nobody can guess, shines coloured light and looks for it on the face, and checks with the depth
/// camera that the face isn't flat. The pictures come from the same unbroken look, so they can't be of somebody else.
final class FaceCheck: NSObject, ObservableObject, ARSessionDelegate {
    enum State: Equatable { case looking, asking(FaceQuiz.Step), hold, film, done, denied, missing }
    @Published private(set) var state = State.looking
    @Published private(set) var hint: String?
    @Published private(set) var passed = 0
    /// The colour the screen is showing, while it's being a lamp.
    @Published private(set) var lamp: Int?
    @Published private(set) var filmed = 0
    /// Three, two, one.
    @Published private(set) var count = 0
    private(set) var portrait: UIImage?
    private(set) var frames: [CGImage] = []
    let session = ARSession()
    var quick = false
    private var quiz = FaceQuiz(), light = Lamp(), litAt: Double?
    private var face: UUID?, lastSeen = 0.0, stepped = 0.0, solid = 0, flat = 0, still = 0, window = CGRect.zero, shot = 0.0,
        seenFilming = 0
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
    func stop() { session.pause(); lamp = nil }
    /// Any break starts it again, with a new order, so nobody can swap faces halfway.
    private func restart(_ why: String?) {
        quiz = FaceQuiz(quick: quick); light = Lamp(); litAt = nil; lamp = nil; face = nil; solid = 0; flat = 0; still = 0; frames = [];
        filmed = 0; count = 0;
        passed = 0; portrait = nil; hint = why; state = .looking
    }
    var asks: Int { quiz.steps.count }
    func session(_ s: ARSession, didFailWithError e: Error) { state = (e as? ARError)?.code == .cameraUnauthorized ? .denied : .missing }
    func sessionInterruptionEnded(_ s: ARSession) { if state != .done { restart("Let's start again.") } }

    func session(_ s: ARSession, didUpdate f: ARFrame) {
        guard ![.done, .denied, .missing].contains(state) else { return }
        let seen = f.anchors.compactMap { $0 as? ARFaceAnchor }.filter(\.isTracked), t = f.timestamp
        if seen.count > 1 { restart("Just you, please."); return }
        let mine = seen.first.flatMap { $0.identifier == face ? $0 : nil }
        // Hiding behind your hand is fine while it films. It's the most Papped thing you can do.
        if state == .film { film(f, t, mine); return }
        guard let a = seen.first else {
            if state != .looking, t - lastSeen > 0.5 { restart("Keep your face in the frame.") }; return
        }
        lastSeen = t
        if state == .looking { face = a.identifier; state = quiz.step.map(State.asking) ?? .hold }
        if a.identifier != face { restart("Keep your face in the frame."); return }
        if let r = Self.relief(f, a) { if r > 0.006 { solid += 1 } else { flat += 1 } }
        if flat > 20, flat > solid { restart("That looks like a picture. It has to be you."); return }

        let look = Self.look(f, a)
        switch state {
        case .asking(let step):
            let e = quiz.see(look, t); if step == .light { shine(f, a, t) }
            switch e {
            case .passed, .finished: hint = nil; stepped = t
            case .swapped: hint = "Never mind. Try this one."
            case .jumped, .wrong: restart("That didn't look right. Let's go again."); return
            case .slow: restart("Take your time. Let's go again."); return
            case .wait: break
            }
            if passed != quiz.at { passed = quiz.at }
            let now = quiz.step.map(State.asking) ?? .hold; if state != now { stepped = t; state = now }
        case .hold:
            still = abs(look.yaw) < 0.14 && look.shut < 0.35 ? still + 1 : 0
            guard still > 14 else { return }
            guard solid > 25 else { if t - stepped > 5 { restart("Hold the phone a little further away.") }; return }
            guard let u = Self.photo(f, a) else { return }
            portrait = u; window = Self.frame(f, a); shot = t + 3; count = 3; seenFilming = 0; state = .film
        default: break
        }
    }
    private func shine(_ f: ARFrame, _ a: ARFaceAnchor, _ t: Double) {
        guard let began = litAt else { litAt = t; lamp = light.order[0]; return }
        let n = Int((t - began) / Lamp.each), into = t - began - Double(n) * Lamp.each
        guard n < 4 else { lamp = nil; quiz.lit(light.worked, t); return }
        if lamp != light.order[n] { lamp = light.order[n] }
        // The screen and the camera both take a moment to change.
        if into > 0.25, let c = Self.colour(f, a) { light.see(c, at: n) }
    }
    private func film(_ f: ARFrame, _ t: Double, _ a: ARFaceAnchor?) {
        if a != nil { lastSeen = t }
        if t < shot, count > 0 {
            if t - lastSeen > 0.6 { restart("Keep your face in the frame."); return }
            let n = Int((shot - t).rounded(.up)); if n != count { count = n }; return
        }
        if count > 0 { count = 0; if let a, case let r = Self.frame(f, a), r.width > 0 { window = r } }
        guard t >= shot else { return }; shot = max(shot + 1 / 12, t)
        if a != nil { seenFilming += 1 }
        if let g = Self.still(f, window) { frames.append(g); filmed = frames.count }
        guard frames.count >= Flip.most else { return }
        guard seenFilming * 2 >= Flip.most else { restart("We lost you while filming. Let's go again."); return }
        state = .done; session.pause()
    }

    static func look(_ f: ARFrame, _ a: ARFaceAnchor) -> Look {
        let m = f.camera.viewMatrix(for: .portrait) * a.transform, x = m.columns.0, z = m.columns.2, b = a.blendShapes
        func v(_ k: ARFaceAnchor.BlendShapeLocation) -> Double { b[k]?.doubleValue ?? 0 }
        // Turning is seen from the camera. Positive is the person's own left.
        return Look(
            yaw: Double(atan2(z.x, z.z)), pitch: Double(atan2(z.y, (z.x * z.x + z.z * z.z).squareRoot())), roll: Double(atan2(x.y, x.x)),
            smile: (v(.mouthSmileLeft) + v(.mouthSmileRight)) / 2, shut: min(v(.eyeBlinkLeft), v(.eyeBlinkRight)),
            brows: max(v(.browInnerUp), (v(.browOuterUpLeft) + v(.browOuterUpRight)) / 2), open: v(.jawOpen), tongue: v(.tongueOut))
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
    /// Head and shoulders, four by five, in the upright picture.
    private static func frame(_ f: ARFrame, _ a: ARFaceAnchor, _ wide: CGFloat = 2.9) -> CGRect {
        let s = CGSize(width: CVPixelBufferGetHeight(f.capturedImage), height: CVPixelBufferGetWidth(f.capturedImage)),
            b = box(f, a, s, .portrait)
        guard b.width > 40 else { return .zero }
        let w = min(s.width, b.width * wide), h = min(s.height, w * 1.25), x = max(0, min(s.width - w, b.midX - w / 2)),
            y = max(0, min(s.height - h, b.midY - h * 0.49))
        return CGRect(x: x, y: s.height - y - h, width: w, height: h)
    }
    private static func photo(_ f: ARFrame, _ a: ARFaceAnchor) -> UIImage? {
        let r = frame(f, a, 2.3); guard r.width > 0 else { return nil }
        return ctx.createCGImage(CIImage(cvPixelBuffer: f.capturedImage).oriented(.right), from: r).map { UIImage(cgImage: $0) }
    }
    private static func still(_ f: ARFrame, _ r: CGRect) -> CGImage? {
        guard r.width > 0 else { return nil }; let k = Flip.cell.width / r.width
        let i = CIImage(cvPixelBuffer: f.capturedImage).oriented(.right).cropped(to: r).transformed(
            by: .init(translationX: -r.minX, y: -r.minY)
        )
        .transformed(by: .init(scaleX: k, y: k))
        return ctx.createCGImage(i, from: CGRect(origin: .zero, size: Flip.cell))
    }
    /// The average colour of the middle of the face.
    private static func colour(_ f: ARFrame, _ a: ARFaceAnchor) -> SIMD3<Double>? {
        let i = CIImage(cvPixelBuffer: f.capturedImage).oriented(.right), b = box(f, a, i.extent.size, .portrait);
        guard b.width > 40 else { return nil }
        let r = CGRect(x: b.minX, y: i.extent.height - b.maxY, width: b.width, height: b.height).insetBy(
            dx: b.width * 0.2, dy: b.height * 0.2)
        let o = i.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: r)]);
        var p = [UInt8](repeating: 0, count: 4)
        ctx.render(o, toBitmap: &p, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return SIMD3(Double(p[0]), Double(p[1]), Double(p[2]))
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
    @State private var was: CGFloat?
    var quick = false
    var done: (UIImage, [CGImage]) -> Void
    var body: some View {
        let w = min(screen.size.width - 96, (screen.size.height - 420) / 1.25)
        VStack(spacing: 0) {
            Text(title).font(.fig(46)).tracking(-1.9).lineSpacing(-8).multilineTextAlignment(.center).minimumScaleFactor(0.7).fixedSize(
                horizontal: false, vertical: true
            ).frame(minHeight: 116, alignment: .bottom).contentTransition(.opacity).animation(.easeInOut(duration: 0.2), value: title)
            ZStack {
                Color.film
                if check.state == .done, let p = check.portrait {
                    Image(uiImage: p).resizable().scaledToFill()
                } else if Camera.isTest {
                    LinearGradient(colors: [Color(white: 0.32), Color(white: 0.1)], startPoint: .top, endPoint: .bottom)
                } else if check.state != .denied, check.state != .missing {
                    Mirror(session: check.session)
                }
                if check.count > 0 {
                    Text("\(check.count)").font(.fig(190)).tracking(-8).foregroundStyle(.white).shadow(
                        color: .black.opacity(0.35), radius: 12
                    )
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: check.count)
                }
            }.frame(width: w, height: w * 1.25).clipped().padding([.horizontal, .top], 10).padding(.bottom, 52).background(Color.card)
                .overlay(alignment: .bottom) { marks.frame(height: 52) }
                .shadow(color: .ink.opacity(0.28), radius: 14, y: 9).rotationEffect(.degrees(-1.1)).padding(.top, 20)
            Text(note).font(.fig(17, .regular)).foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.horizontal, 30)
                .padding(.top, 22).frame(minHeight: 70, alignment: .top).fixedSize(horizontal: false, vertical: true)
            if check.state == .denied {
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(
                    InkButton()
                ).padding(.horizontal, 40)
            }
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // The whole page lights up, so there's enough of it to show on a face.
            .background {
                if let l = check.lamp { let c = Lamp.colours[l]; Color(red: c.x, green: c.y, blue: c.z).padding(-200).ignoresSafeArea() }
            }
            .onAppear {
                check.quick = quick; if !Camera.isTest { check.start(); UIApplication.shared.isIdleTimerDisabled = true }
            }
            .onDisappear {
                check.stop(); bright(false); UIApplication.shared.isIdleTimerDisabled = false
            }
            .onChange(of: check.lamp != nil) { _, on in bright(on) }
            .sensoryFeedback(.impact(weight: .medium), trigger: check.passed).sensoryFeedback(.success, trigger: check.state == .done)
            .sensoryFeedback(.impact, trigger: check.count)
            .onChange(of: check.state) { _, s in
                guard s == .done, let p = check.portrait else { return }; let f = check.frames
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(900)); done(p, f)
                }
            }
    }
    private func bright(_ on: Bool) {
        guard !Camera.isTest, let s = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.screen else {
            return
        }
        if on { was = was ?? s.brightness; s.brightness = 1 } else if let w = was { s.brightness = w; was = nil }
    }
    /// One ring for each thing asked, then a strip that fills while it films.
    @ViewBuilder private var marks: some View {
        if check.state == .film {
            HStack(spacing: 3) {
                ForEach(0..<Flip.most, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(i < check.filmed ? Color.flashRed : Color.ink.opacity(0.16)).frame(
                        width: 5, height: 13)
                }
            }
        } else if !quick {
            HStack(spacing: 13) {
                ForEach(0..<max(check.asks, 1), id: \.self) { i in
                    Ring().stroke(Color.ink.opacity(0.25), lineWidth: 1.5).overlay {
                        GreaseRing(on: i < check.passed || check.state == .done || check.state == .hold, width: 3.5)
                    }.frame(width: 24, height: 22)
                }
            }
        }
    }
    private var title: String {
        switch check.state {
        case .looking: "Look at\nthe camera.";
        case .asking(let s): s.words;
        case .hold: "Now look\nstraight at it.";
        case .film: check.count > 0 ? "Get ready." : "Now do\nanything.";
        case .done: "That's you.";
        case .denied: "Papped can't\nsee you.";
        case .missing: "Not on\nthis iPhone."
        }
    }
    private var note: String {
        switch check.state {
        case .denied: "Allow the camera in Settings, then come back.";
        case .missing: "The face check needs an iPhone with Face ID.";
        case .film: "Laugh, hide, turn around. Two and a half seconds.";
        case .asking(.light): "Your screen changes colour, and we look for it on your face.";
        case .done: "Cutting you out.";
        default: check.hint ?? "This checks there's a real person here. It doesn't work out who you are, and only your picture is kept."
        }
    }
}
