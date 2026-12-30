import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// A moving picture of somebody: up to thirty frames on one sheet, cut out like paper and played like a flipbook.
///
/// A sheet with one frame is an ordinary picture, so everything that shows a flipbook shows those too.
struct Flip: Codable, Hashable {
    enum Back: String, Codable, CaseIterable { case yellow, red, blue, pink, paper, black, none, room }
    static let most = 30, cell = CGSize(width: 400, height: 500), biggest = 2_500_000
    /// Cut out, and as it was filmed. You keep both. Friends are only sent the one you chose.
    var cut: UUID?, room: UUID?
    var count = Flip.most
    var back = Back.yellow
    /// Filmed during the face check, not picked from the gallery.
    var live = false
    var file: UUID? { back == .room ? room : cut }

    /// The first version had sixteen frames, four to a row.
    static func across(_ n: Int) -> Int { n > 16 ? 5 : min(n, 4) }
    static func rows(_ n: Int) -> Int { (n + across(n) - 1) / across(n) }
    static func each(_ n: Int) -> Double { n > 16 ? 1 / 12 : 0.115 }
    /// There and back again, then a rest, so a list of friends isn't a wall of things moving.
    static func frame(_ t: Double, of n: Int, resting: Bool) -> Int {
        guard n > 1 else { return 0 }
        let loop = 2 * n - 2, k = Int((t / each(n)).rounded(.down)) % (resting ? loop + 40 : loop)
        return k >= loop ? 0 : k < n ? k : loop - k
    }
    /// How far a still picture leans, a few times a second, so it isn't stuck to the page.
    static func rock(_ t: Double) -> Double { (sin((t * 7).rounded(.down) / 7 * 2.1) * 3.4 * 2).rounded() / 2 }
    /// The frames on a sheet. Checked first, because sheets also arrive from other people's phones.
    static func frames(_ d: Data, count n: Int, small: Bool) -> [CGImage]? {
        guard (1...most).contains(n), d.count <= biggest, let s = CGImageSourceCreateWithData(d as CFData, nil),
            let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any], let w = p[kCGImagePropertyPixelWidth] as? Int,
            let h = p[kCGImagePropertyPixelHeight] as? Int, w == Int(cell.width) * across(n), h == Int(cell.height) * rows(n),
            let all = CGImageSourceCreateThumbnailAtIndex(
                s, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: small ? max(w, h) / 2 : max(w, h),
                ] as CFDictionary)
        else { return nil }
        let x = all.width / across(n), y = all.height / rows(n)
        return (0..<n).compactMap { all.cropping(to: CGRect(x: $0 % across(n) * x, y: $0 / across(n) * y, width: x, height: y)) }
    }
}

/// Cuts a person out of a few frames, leaving a white edge the way scissors would.
enum Scissors {
    private static let ctx = CIContext()
    /// Two sheets, cut out and as filmed. Nothing when there's nobody to cut out.
    static func cut(_ frames: [CGImage]) -> (cut: Data, room: Data)? {
        let n = min(frames.count, Flip.most), c = Flip.cell, all = CGRect(origin: .zero, size: c)
        guard n > 0, let a = sheet(n, clear: true), let b = sheet(n, clear: false) else { return nil }
        let look = VNGeneratePersonSegmentationRequest(), hand = VNSequenceRequestHandler()
        look.qualityLevel = .accurate; look.outputPixelFormat = kCVPixelFormatType_OneComponent8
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
            try? hand.perform([look], on: flat)
            guard let m = look.results?.first?.pixelBuffer, cover(m) > 0.05 else { continue }
            found += 1
            let s = CIImage(cvPixelBuffer: m, options: [.colorSpace: NSNull()])
            let mask = crisp(s.transformed(by: .init(scaleX: c.width / s.extent.width, y: c.height / s.extent.height)), 6).clampedToExtent()
            let wide = CIFilter.morphologyMaximum(); wide.inputImage = mask; wide.radius = 8
            guard let w = wide.outputImage else { continue }
            let edge = crisp(w.applyingGaussianBlur(sigma: 3), 5).cropped(to: all)
            let paper = CIImage(color: CIColor(red: 0.985, green: 0.98, blue: 0.965)).cropped(to: all)
            let on = CIFilter.blendWithRedMask(); on.inputImage = img; on.backgroundImage = paper; on.maskImage = mask.cropped(to: all)
            let out = CIFilter.blendWithRedMask(); out.inputImage = on.outputImage;
            out.backgroundImage = CIImage(color: .clear).cropped(to: all); out.maskImage = edge
            if let o = out.outputImage, let g = ctx.createCGImage(o, from: all) { a.draw(g, in: at) }
        }
        guard found * 4 >= n * 3, let x = a.makeImage().flatMap({ pack($0, 0.8) }), let y = b.makeImage().flatMap({ pack($0, 0.72) }) else {
            return nil
        }
        return (x, y)
    }
    private static func sheet(_ n: Int, clear: Bool) -> CGContext? {
        CGContext(
            data: nil, width: Int(Flip.cell.width) * Flip.across(n), height: Int(Flip.cell.height) * Flip.rows(n), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: (clear ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)
    }
    private static func crisp(_ i: CIImage, _ k: CGFloat) -> CIImage {
        i.applyingFilter(
            "CIColorMatrix",
            parameters: ["inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0.5 - k / 2, y: 0, z: 0, w: 0)]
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
    private static func pack(_ i: CGImage, _ q: CGFloat) -> Data? {
        let d = NSMutableData(); guard let to = CGImageDestinationCreateWithData(d, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, i, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
        return CGImageDestinationFinalize(to) ? d as Data : nil
    }
    /// Head and shoulders around a face, in a photo somebody picked. The box is in the photo's own points, from the top left.
    static func crop(_ u: UIImage, around f: CGRect) -> CGImage? {
        let w = min(u.size.width, u.size.height / 1.25, f.width * 2.9), h = w * 1.25
        let x = max(0, min(u.size.width - w, f.midX - w / 2)), y = max(0, min(u.size.height - h, f.midY - h * 0.49))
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
        d.flips = kept; d.flip = Flip(cut: a, room: b, count: count, back: d.flip?.back ?? .none, live: live); data = d
        gone.flatMap { [$0.cut, $0.room] }.compactMap { $0 }.forEach(scrap); announce(faces: true)
    }
    func back(_ b: Flip.Back) { guard data.flip != nil, data.flip?.back != b else { return }; data.flip?.back = b }
    /// The friend, or you, by name. Used where only a name was written down.
    func friend(named n: String) -> Friend? { friends.first { $0.name == n } }
}
