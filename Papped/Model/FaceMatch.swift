import CoreImage
import CoreML
import UIKit
import Vision

/// Whether two faces are the same person. All of it happens on this phone.
///
/// A face is found and straightened, then a trained network (SFace, from OpenCV's model collection, Apache 2.0) turns it into 128 numbers.
/// Two photos of one person give numbers that point the same way. The numbers are worked out when they're needed and never saved or sent.
enum FaceMatch {
    /// Measured on 52 faces: above `same`, two photos were the wrong person about 1 time in 50. `sure` was never wrong with one photo.
    static let same = 0.36, sure = 0.45, lead = 0.1
    private static let model: MLModel? = {
        guard let u = Bundle.main.url(forResource: "FaceNumbers", withExtension: "mlmodelc") else { return nil }
        return try? MLModel(contentsOf: u)
    }()
    private static let ctx = CIContext()
    /// Where the eyes, nose and corners of the mouth go in the 112 by 112 picture the network was trained on.
    private static let places: [CGPoint] = [
        .init(x: 38.2946, y: 51.6963), .init(x: 73.5318, y: 51.5014), .init(x: 56.0252, y: 71.7366), .init(x: 41.5493, y: 92.3655),
        .init(x: 70.7299, y: 92.2041),
    ]

    /// The numbers for the face in a box (measured from 0 to 1, from the top left), or the biggest face when there's no box.
    static func numbers(_ g: CGImage, in box: CGRect? = nil) -> [Double]? {
        let size = CGSize(width: g.width, height: g.height), look = VNDetectFaceLandmarksRequest()
        if let b = box {
            look.inputFaceObservations = [
                VNFaceObservation(boundingBox: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height))
            ]
        }
        try? VNImageRequestHandler(cgImage: g, orientation: .up).perform([look])
        guard let f = look.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }), let l = f.landmarks,
            f.boundingBox.width * size.width > 44, let p = points(l, size), let t = fit(p)
        else { return nil }
        let flip = CGAffineTransform(scaleX: 1, y: -1), k = hypot(t.a, t.b)
        let up = flip.concatenating(.init(translationX: 0, y: size.height)).concatenating(t).concatenating(flip).concatenating(
            .init(translationX: 0, y: 112))
        let raw = CIImage(cgImage: g), soft = k < 0.5 ? raw.applyingGaussianBlur(sigma: 0.35 / k) : raw
        let face = soft.transformed(by: up), all = CGRect(x: 0, y: 0, width: 112, height: 112)
        // Both ways round, then averaged, which steadies it.
        let turned = face.transformed(by: CGAffineTransform(scaleX: -1, y: 1).concatenating(.init(translationX: 112, y: 0)))
        guard let a = run(face, all), let b = run(turned, all) else { return nil }
        return unit(zip(a, b).map(+))
    }
    private static func run(_ i: CIImage, _ r: CGRect) -> [Double]? {
        guard let model, let c = ctx.createCGImage(i, from: r),
            let to = model.modelDescription.inputDescriptionsByName["face"]?.imageConstraint,
            let v = try? MLFeatureValue(cgImage: c, constraint: to), let d = try? MLDictionaryFeatureProvider(dictionary: ["face": v]),
            let o = try? model.prediction(from: d).featureValue(for: "print")?.multiArrayValue
        else { return nil }
        return (0..<o.count).map { o[$0].doubleValue }
    }
    static func unit(_ v: [Double]) -> [Double] { let n = max(1e-9, v.map { $0 * $0 }.reduce(0, +).squareRoot()); return v.map { $0 / n } }
    static func score(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).map(*).reduce(0, +) }
    /// Several photos of one person are steadier than one.
    static func mean(_ all: [[Double]]) -> [Double]? {
        guard let f = all.first else { return nil }
        return unit(all.dropFirst().reduce(f) { zip($0, $1).map(+) })
    }
    /// The friend it looks like, if one is clearly ahead of the rest.
    static func pick(_ v: [Double], from all: [(String, [Double])]) -> String? {
        let s = all.map { ($0.0, score(v, $0.1)) }.sorted { $0.1 > $1.1 }
        guard let a = s.first, a.1 > sure, s.count < 2 || a.1 - s[1].1 > lead else { return nil }
        return a.0
    }
    private static func points(_ l: VNFaceLandmarks2D, _ size: CGSize) -> [CGPoint]? {
        guard let a = l.leftEye, let b = l.rightEye, let m = l.outerLips, let n = l.noseCrest ?? l.nose else { return nil }
        func at(_ r: VNFaceLandmarkRegion2D) -> [CGPoint] {
            r.pointsInImage(imageSize: size).map { CGPoint(x: $0.x, y: size.height - $0.y) }
        }
        func mid(_ p: [CGPoint]) -> CGPoint {
            let n = CGFloat(max(1, p.count)); return CGPoint(x: p.map(\.x).reduce(0, +) / n, y: p.map(\.y).reduce(0, +) / n)
        }
        let eyes = [mid(at(a)), mid(at(b))].sorted { $0.x < $1.x }, turn = atan2(eyes[1].y - eyes[0].y, eyes[1].x - eyes[0].x)
        let c = cos(turn), s = sin(turn), lips = at(m), nose = at(n)
        func along(_ q: CGPoint) -> CGFloat { q.x * c + q.y * s }
        func down(_ q: CGPoint) -> CGFloat { q.y * c - q.x * s }
        guard let tip = nose.max(by: { down($0) < down($1) }), let left = lips.min(by: { along($0) < along($1) }),
            let right = lips.max(by: { along($0) < along($1) })
        else { return nil }
        return eyes + [tip, left, right]
    }
    /// The turn, size and shift that puts five points as close as possible to where they belong.
    private static func fit(_ p: [CGPoint]) -> CGAffineTransform? {
        let n = CGFloat(p.count), mx = p.map(\.x).reduce(0, +) / n, my = p.map(\.y).reduce(0, +) / n
        let ux = places.map(\.x).reduce(0, +) / n, uy = places.map(\.y).reduce(0, +) / n; var a: CGFloat = 0, b: CGFloat = 0, d: CGFloat = 0
        for (q, t) in zip(p, places) {
            let x = q.x - mx, y = q.y - my, u = t.x - ux, v = t.y - uy; a += x * u + y * v; b += x * v - y * u; d += x * x + y * y
        }
        guard d > 0 else { return nil }; a /= d; b /= d; guard hypot(a, b) > 0.001 else { return nil }
        return CGAffineTransform(a: a, b: b, c: -b, d: a, tx: ux - a * mx + b * my, ty: uy - b * mx - a * my)
    }
}

extension Store {
    /// Photos we know are of somebody, because they came out of a face check: the live photo, and two moments from the film.
    private func proof(_ live: UUID?, _ f: Flip?) -> [CGImage] {
        var out = [live.flatMap(image)?.cgImage].compactMap { $0 }
        if let f, f.live, let d = f.file.flatMap(raw), let r = Flip.frames(d, count: f.count, small: false), r.count > 11 {
            out += [r[3], r[11]]
        }
        return out
    }
    /// Is this you? Nothing when there's no face check to compare with, or no clear face in the new one.
    func isMe(_ g: CGImage) async -> Bool? {
        let mine = proof(data.portrait, nil); guard !mine.isEmpty else { return nil }
        return await Task.detached(priority: .userInitiated) {
            guard let me = FaceMatch.mean(mine.compactMap { FaceMatch.numbers($0) }), let v = FaceMatch.numbers(g) else { return nil }
            return FaceMatch.score(v, me) > FaceMatch.same
        }.value
    }
    /// Friends who said their friends' phones may suggest them. Nobody else is ever compared.
    var findable: [Friend] { friends.filter { $0.find == true && $0.flip?.live == true } }
    /// A guess for each face, for you to say yes or no to.
    func guesses(_ picks: [Pick]) async -> [String: Friend] {
        let known = findable; guard !known.isEmpty else { return [:] }
        let proofs = known.map { ($0.id, proof($0.portrait, $0.flip)) }, faces = picks.map { ($0.id, $0.image.cgImage, $0.faces) }
        let found = await Task.detached(priority: .userInitiated) { () -> [String: String] in
            let all = proofs.compactMap { p in FaceMatch.mean(p.1.compactMap { FaceMatch.numbers($0) }).map { (p.0, $0) } }
            var out: [String: String] = [:]
            for (id, g, boxes) in faces {
                guard let g else { continue }; var used = Set<String>()
                for (i, b) in boxes.enumerated() {
                    // One person can't be in a photo twice.
                    if let v = FaceMatch.numbers(g, in: b), let w = FaceMatch.pick(v, from: all), used.insert(w).inserted {
                        out["\(id)-\(i)"] = w
                    }
                }
            }
            return out
        }.value
        return found.compactMapValues { w in known.first { $0.id == w } }
    }
}
