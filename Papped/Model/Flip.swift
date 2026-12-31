import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// A moving picture of somebody: up to forty frames on one sheet, cut out like paper and played like a flipbook.
///
/// A sheet with one frame is an ordinary picture, so everything that shows a flipbook shows those too.
struct Flip: Codable, Hashable {
    enum Back: String, Codable, CaseIterable {
        case yellow, red, blue, pink, paper, black, none, room
        static let papers: [Back] = [.yellow, .pink, .blue, .red, .paper]
        /// Everyone starts with a colour of their own.
        static func of(_ name: String) -> Back { [.yellow, .red, .blue, .pink][name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4] }
    }
    static let most = 40, cell = CGSize(width: 400, height: 500), biggest = 2_500_000
    /// Cut out, and as it was filmed. You keep both. Friends are only sent the one you chose.
    var cut: UUID?, room: UUID?
    var count = Flip.most
    var back = Back.yellow
    /// Filmed during the face check, not picked from the gallery.
    var live = false
    /// Something they cut out themselves, rather than their face.
    var sticker: Bool?
    /// Where their chin gets to, from 0 at the top to 1 at the bottom, so nobody's face is ever cut off.
    var chin: Double?
    /// The sides they're holding a hand up on: 1 for the left, 2 for the right, 3 for both.
    var hands: Int?
    /// How far left and right their head goes, hair and ears and all, from 0 to 1. Only this much may lean out of the sides.
    var sides: [Double]?
    var file: UUID? { back == .room ? room : cut }
    /// From somebody else's phone, with every number kept inside what it can be.
    var sane: Flip {
        var f = self; f.chin = chin?.inside(0...1); f.hands = hands.map { min(3, max(0, $0)) }
        f.sides = sides?.count == 2 ? sides?.map { $0.inside(0...1) } : nil; return f
    }

    /// The first version had sixteen frames, four to a row. The second had thirty, five to a row.
    static func across(_ n: Int) -> Int { n > 30 ? 8 : n > 16 ? 5 : min(n, 4) }
    static func rows(_ n: Int) -> Int { (n + across(n) - 1) / across(n) }
    /// Steps a second.
    static func pace(_ n: Int) -> Double { n > 16 ? 30 : 12 }
    /// Which frame to show at each step, there and back, forever. It slows down a little into each turn instead of bouncing off it.
    static func path(from a: Int, to b: Int) -> [Int] {
        guard b > a else { return [a] }
        let n = Int((Double(b - a) * 1.25).rounded(.up))
        let there = (0...n).map { i -> Int in
            let u = Double(i) / Double(n), e = u + 0.5 * (u * u * (3 - 2 * u) - u); return a + Int((e * Double(b - a)).rounded())
        }
        return there + there.dropFirst().dropLast().reversed()
    }
    /// Where to turn round: the stillest moments near the start and the end, because turning in the middle of a move is what looks wrong.
    static func turns(_ moved: [Double]) -> (Int, Int) {
        let n = moved.count + 1, q = n / 4; guard n > 8 else { return (0, n - 1) }
        let a = (0..<q).min { moved[$0] < moved[$1] } ?? 0, b = (n - 1 - q..<n - 1).min { moved[$0] < moved[$1] } ?? n - 2
        return (a, b + 1)
    }
    /// How far to nudge each frame so a shaky hand doesn't show. Slow moves are left alone; only the wobble on top of them goes.
    static func steady(_ p: [CGPoint]) -> [CGSize] {
        p.indices.map { i in
            var x = 0.0, y = 0.0, w = 0.0
            for j in max(0, i - 6)...min(p.count - 1, i + 6) {
                let d = Double(i - j), k = exp(-d * d / 18); x += p[j].x * k; y += p[j].y * k; w += k
            }
            return CGSize(width: p[i].x - x / w, height: p[i].y - y / w)
        }
    }
    /// The part of a wide film to keep: their whole head, wherever it went, with room for hair. And how far to nudge each frame.
    static func fit(_ faces: [CGRect], in s: CGSize) -> (CGRect, [CGSize])? {
        let ok = faces.filter { $0.width > 10 }; guard !ok.isEmpty, let start = ok.first else { return nil }
        let f = faces.map { $0.width > 10 ? $0 : start }, move = steady(f.map { CGPoint(x: $0.midX, y: $0.midY) })
        var need = CGRect.null
        for (b, d) in zip(f, move) {
            need = need.union(
                CGRect(
                    x: b.minX - b.width * 0.42 - d.width, y: b.minY - b.height * 0.62 - d.height, width: b.width * 1.84,
                    height: b.height * 1.87))
        }
        let mid = f.map(\.width).sorted()[f.count / 2], w = min(s.width, max(mid * 2.35, need.width, need.height / 1.25)), h = w * 1.25
        let x = need.midX - w / 2, y = min(need.minY, need.midY - h * 0.47)
        return (CGRect(x: max(0, min(s.width - w, x)), y: max(0, min(s.height - h, y)), width: w, height: h), move)
    }
    /// The whole sheet, smaller if that's all that's needed. Checked first, because sheets also arrive from other people's phones.
    static func sheet(_ d: Data, count n: Int, scale: Double) -> CGImage? {
        guard (1...most).contains(n), d.count <= biggest, let s = CGImageSourceCreateWithData(d as CFData, nil),
            let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any], let w = p[kCGImagePropertyPixelWidth] as? Int,
            let h = p[kCGImagePropertyPixelHeight] as? Int, w == Int(cell.width) * across(n), h == Int(cell.height) * rows(n)
        else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            s, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: Int((Double(max(w, h)) * scale).rounded()),
            ] as CFDictionary)
    }
    /// The same sheet, squeezed harder, for sticking on things.
    static func lighter(_ d: Data, count n: Int) -> Data? {
        guard let s = sheet(d, count: n, scale: 1) else { return nil }
        return UIImage(cgImage: s).heicData().flatMap { $0.count < d.count ? $0 : Scissors.pack(s, 0.45) }
    }
    static func frames(_ d: Data, count n: Int, small: Bool) -> [CGImage]? {
        // Three fifths of a frame is a whole number of dots. Anything else and the frames don't line up.
        guard let all = sheet(d, count: n, scale: small ? 0.6 : 1) else { return nil }
        let x = all.width / across(n), y = all.height / rows(n)
        return (0..<n).compactMap { all.cropping(to: CGRect(x: $0 % across(n) * x, y: $0 / across(n) * y, width: x, height: y)) }
    }
}

/// Cuts a person out of a few frames, cleanly, hair and all.
enum Scissors {
    private static let ctx = CIContext()
    /// Two sheets, cut out and as filmed. Nothing when there's nobody to cut out.
    static func cut(_ frames: [CGImage]) -> (cut: Data, room: Data)? {
        let n = min(frames.count, Flip.most), c = Flip.cell, all = CGRect(origin: .zero, size: c)
        guard n > 0, let a = sheet(n, clear: true), let b = sheet(n, clear: false) else { return nil }
        var found = 0
        for (i, f) in frames.prefix(n).enumerated() {
            let raw = CIImage(cgImage: f), k = max(c.width / raw.extent.width, c.height / raw.extent.height)
            let u = raw.transformed(by: .init(scaleX: k, y: k)), dx = (u.extent.width - c.width) / 2, dy = (u.extent.height - c.height) / 2
            let img = u.transformed(by: .init(translationX: -dx, y: -dy)).cropped(to: all)
            guard let flat = ctx.createCGImage(img, from: all) else { return nil }
            let at = CGRect(
                x: CGFloat(i % Flip.across(n)) * c.width, y: CGFloat(Flip.rows(n) - 1 - i / Flip.across(n)) * c.height, width: c.width,
                height: c.height)
            b.draw(flat, in: at)
            guard let mask = outline(flat) else { continue }; found += 1
            let out = CIFilter.blendWithRedMask(); out.inputImage = img
            out.backgroundImage = CIImage(color: .clear).cropped(to: all); out.maskImage = mask.cropped(to: all)
            if let o = out.outputImage, let g = ctx.createCGImage(o, from: all) { a.draw(g, in: at) }
        }
        guard found * 2 >= n, let x = a.makeImage().flatMap({ pack($0, 0.8) }), let y = b.makeImage().flatMap({ pack($0, 0.72) }) else {
            return nil
        }
        return (x, y)
    }
    /// Where they are in one frame. The same tool that lifts people out of photos does the edge, because it can follow hair. The older one,
    /// which only knows people, is there for when that finds nothing.
    private static func outline(_ g: CGImage) -> CIImage? {
        let c = CGSize(width: g.width, height: g.height), lift = VNGenerateForegroundInstanceMaskRequest(),
            hand = VNImageRequestHandler(cgImage: g)
        try? hand.perform([lift])
        func fit(_ m: CVPixelBuffer) -> CIImage {
            let s = CIImage(cvPixelBuffer: m, options: [.colorSpace: NSNull()])
            return s.transformed(by: .init(scaleX: c.width / s.extent.width, y: c.height / s.extent.height))
        }
        if let r = lift.results?.first, !r.allInstances.isEmpty,
            let m = try? r.generateScaledMaskForImage(forInstances: r.allInstances, from: hand)
        {
            // Half a step inside the edge, so none of the room comes along.
            let i = fit(m);
            if share(i, c) > 0.08 { return crisp(i.clampedToExtent().applyingGaussianBlur(sigma: 1), 1.7, 0.6).cropped(to: i.extent) }
        }
        let look = VNGeneratePersonSegmentationRequest(); look.qualityLevel = .accurate;
        look.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? hand.perform([look]); guard let m = look.results?.first?.pixelBuffer, cover(m) > 0.05 else { return nil }
        return crisp(fit(m), 2.4, 0.58)
    }
    private static func share(_ i: CIImage, _ c: CGSize) -> Double {
        var p: Swift.Float = 0
        ctx.render(
            i.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: CGRect(origin: .zero, size: c))]),
            toBitmap: &p,
            rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .Rf, colorSpace: nil)
        return Double(p)
    }
    private static func sheet(_ n: Int, clear: Bool) -> CGContext? {
        CGContext(
            data: nil, width: Int(Flip.cell.width) * Flip.across(n), height: Int(Flip.cell.height) * Flip.rows(n), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: (clear ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)
    }
    /// A harder edge, `k` times steeper, around where the mask crosses `at`.
    private static func crisp(_ i: CIImage, _ k: CGFloat, _ at: CGFloat) -> CIImage {
        i.applyingFilter(
            "CIColorMatrix",
            parameters: ["inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0.5 - k * at, y: 0, z: 0, w: 0)]
        ).applyingFilter("CIColorClamp")
    }
    /// How much of the frame is a person.
    private static func cover(_ m: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddress(m)?.assumingMemoryBound(to: UInt8.self) else { return 0 }
        let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), row = CVPixelBufferGetBytesPerRow(m); var n = 0, on = 0
        for y in stride(from: 0, to: h, by: 8) { for x in stride(from: 0, to: w, by: 8) { n += 1; if p[y * row + x] > 127 { on += 1 } } }
        return Double(on) / Double(max(1, n))
    }
    /// The lowest the chin gets, looking at a few moments of the film.
    static func chin(_ d: Data, _ n: Int) -> (chin: Double, hands: Int, sides: [Double])? {
        guard let f = Flip.frames(d, count: n, small: true) else { return nil }; var low: Double?, side = 0, left = 1.0, right = 0.0
        for i in stride(from: 0, to: n, by: max(1, n / 5)) {
            let look = VNDetectFaceRectanglesRequest(), hand = VNDetectHumanHandPoseRequest(), h = VNImageRequestHandler(cgImage: f[i])
            try? h.perform([look]); try? h.perform([hand])
            guard let b = look.results?.map(\.boundingBox).max(by: { $0.width < $1.width }) else { continue };
            low = max(low ?? 0, 1 - b.minY); left = min(left, b.minX - b.width * 0.24); right = max(right, b.maxX + b.width * 0.24)
            for o in hand.results ?? [] {
                let x = ((try? o.recognizedPoints(.all))?.values.filter { $0.confidence > 0.3 }.map(\.location.x) ?? []).sorted()
                if x.count > 4 { let m = x[x.count / 2]; if m < b.minX { side |= 1 } else if m > b.maxX { side |= 2 } }
            }
        }
        // The box stops at the lips on some faces, so a little more.
        return low.map { (min(1, $0 + 0.03), side, [max(0, left), min(1, right)]) }
    }
    static func pack(_ i: CGImage, _ q: CGFloat) -> Data? {
        let d = NSMutableData(); guard let to = CGImageDestinationCreateWithData(d, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, i, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
        return CGImageDestinationFinalize(to) ? d as Data : nil
    }
    /// Head and shoulders around a face, in a photo somebody picked. The box is in the photo's own points, from the top left.
    static func crop(_ u: UIImage, around f: CGRect) -> CGImage? {
        let w = min(u.size.width, u.size.height / 1.25, f.width * 2.35), h = w * 1.25
        let x = max(0, min(u.size.width - w, f.midX - w / 2)), y = max(0, min(u.size.height - h, f.midY - h * 0.47))
        let o = UIGraphicsImageRendererFormat(); o.scale = 1
        return UIGraphicsImageRenderer(size: Flip.cell, format: o).image { _ in
            let k = Flip.cell.width / w; u.draw(in: CGRect(x: -x * k, y: -y * k, width: u.size.width * k, height: u.size.height * k))
        }.cgImage
    }
}

extension Store {
    /// Your new picture.
    func setFlip(_ s: (cut: Data, room: Data), count: Int, live: Bool) {
        let a = UUID(), b = UUID(); guard write(s.cut, a), write(s.room, b) else { return }
        // The last few are kept, so you can go back to one.
        var d = data, kept = [d.flip].compactMap { $0 } + (d.flips ?? []); let gone = kept.dropFirst(Store.faces - 1);
        kept = Array(kept.prefix(Store.faces - 1))
        d.flips = kept; d.flip = Flip(cut: a, room: b, count: count, back: d.flip?.back ?? Flip.Back.none, live: live); data = d
        gone.flatMap { [$0.cut, $0.room] }.compactMap { $0 }.forEach(scrap); announce(faces: true)
        Task { @MainActor in await chins() }
    }
    /// Just your letter. The picture you were wearing goes back with the others.
    func bare() { guard let f = data.flip else { return }; var d = data; d.flips = [f] + (d.flips ?? []); d.flip = nil; data = d }
    /// Cuts it out again from how it was filmed. For pictures made when the edge was rougher.
    func recut() async {
        guard data.cuts != 3 else { return }
        if data.cuts != 2 { await recutMine() }
        for i in (data.friends ?? []).indices where data.friends?[i].isExample == true {
            if let c = data.friends?[i].flip?.cut { erase(c) }; data.friends?[i].flip = nil
        }
        data.cuts = 3; if data.flip != nil { announce(faces: true) }
    }
    private func recutMine() async {
        for f in [data.flip].compactMap({ $0 }) + (data.flips ?? []) {
            guard let old = f.cut, let d = f.room.flatMap(raw) else { continue }; let n = f.count
            let new = await Task.detached(priority: .utility) { Flip.frames(d, count: n, small: false).flatMap(Scissors.cut)?.cut }.value
            let id = UUID(); guard let new, write(new, id) else { continue }
            if data.flip?.cut == old { data.flip?.cut = id }
            if let i = data.flips?.firstIndex(where: { $0.cut == old }) { data.flips?[i].cut = id }
            scrap(old)
        }
    }
    /// Finds the chin in every picture that doesn't say where it is.
    func chins() async {
        for f in [data.flip].compactMap({ $0 }) + (data.flips ?? []) + friends.compactMap(\.flip) where f.chin == nil || f.sides == nil {
            guard let id = f.file, let d = raw(id) else { continue }; let n = f.count
            let c = await Task.detached(priority: .utility) { Scissors.chin(d, n) ?? (0.52, 0, [1, 0]) }.value
            if data.flip?.file == id { data.flip?.chin = c.chin; data.flip?.hands = c.hands; data.flip?.sides = c.sides }
            if let i = data.flips?.firstIndex(where: { $0.file == id }) {
                data.flips?[i].chin = c.chin; data.flips?[i].hands = c.hands; data.flips?[i].sides = c.sides
            }
            if let i = data.friends?.firstIndex(where: { $0.flip?.file == id }) {
                data.friends?[i].flip?.chin = c.chin; data.friends?[i].flip?.hands = c.hands; data.friends?[i].flip?.sides = c.sides
            }
        }
    }
    func back(_ b: Flip.Back) { guard data.flip != nil, data.flip?.back != b else { return }; data.flip?.back = b }
}
