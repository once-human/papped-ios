import SwiftUI

/// A sheet of frames, ready to play.
final class Reel: Sendable {
    let sheet: CGImage, count: Int
    /// The order the frames are shown in, there and back.
    let path: [Int]
    init(_ sheet: CGImage, count: Int) {
        self.sheet = sheet; self.count = count
        let t = Flip.turns(Self.moved(sheet, count)); path = Flip.path(from: t.0, to: t.1)
    }
    /// Where a frame is on the sheet, from 0 to 1. A dot or two in from the edge, so its neighbours don't show.
    func at(_ i: Int) -> CGRect {
        let x = Flip.across(count), y = Flip.rows(count), w = 1 / Double(x), h = 1 / Double(y)
        return CGRect(x: Double(i % x) * w, y: Double(i / x) * h, width: w, height: h).insetBy(
            dx: 1.5 / Double(sheet.width), dy: 2 / Double(sheet.height))
    }
    var first: CGImage? {
        let i = path.first ?? 0, w = sheet.width / Flip.across(count), h = sheet.height / Flip.rows(count)
        return sheet.cropping(to: CGRect(x: i % Flip.across(count) * w, y: i / Flip.across(count) * h, width: w, height: h))
    }
    /// How much changes from each frame to the next, on a tiny copy.
    private static func moved(_ s: CGImage, _ n: Int) -> [Double] {
        let x = 16, y = 20, w = Flip.across(n) * x, h = Flip.rows(n) * y; var p = [UInt8](repeating: 0, count: w * h)
        guard n > 1,
            let c = CGContext(
                data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        c.interpolationQuality = .medium; c.draw(s, in: CGRect(x: 0, y: 0, width: w, height: h)); c.flush()
        func dot(_ i: Int, _ a: Int, _ b: Int) -> Int { Int(p[(i / Flip.across(n) * y + b) * w + i % Flip.across(n) * x + a]) }
        return (0..<n - 1).map { i in
            var d = 0; for b in 0..<y { for a in 0..<x { d += abs(dot(i, a, b) - dot(i + 1, a, b)) } }; return Double(d)
        }
    }
}

/// Film grain, in the picture and not on top of it: strongest in the middle tones, none outside the edge, and different on every frame.
enum Grain {
    private static let side = 512
    /// Noise with a little size to it, so it looks like silver and not like static.
    private static let noise: [Double] = {
        var r = SystemRandomNumberGenerator(); let n = side, raw = (0..<n * n).map { _ in Double.random(in: -1...1, using: &r) }
        var out = [Double](repeating: 0, count: n * n), sum = 0.0
        for y in 0..<n {
            for x in 0..<n {
                let l = (x + n - 1) % n, e = (x + 1) % n, u = (y + n - 1) % n * n, d = (y + 1) % n * n, m = y * n
                let v =
                    raw[m + x] + 0.45 * (raw[m + l] + raw[m + e] + raw[u + x] + raw[d + x]) + 0.2
                    * (raw[u + l] + raw[u + e] + raw[d + l] + raw[d + e])
                out[m + x] = v; sum += v * v
            }
        }
        let k = 1 / (sum / Double(n * n)).squareRoot(); return out.map { $0 * k }
    }()
    static func on(_ s: CGImage) -> CGImage? {
        let w = s.width, h = s.height
        guard
            let c = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let d = c.data
        else { return nil }
        c.draw(s, in: CGRect(x: 0, y: 0, width: w, height: h)); let p = d.assumingMemoryBound(to: UInt8.self)
        noise.withUnsafeBufferPointer { g in
            for y in 0..<h {
                let row = (y % side) * side
                for x in 0..<w {
                    let i = (y * w + x) * 4, a = Double(p[i + 3]); if a == 0 { continue }
                    let r = Double(p[i]), e = Double(p[i + 1]), b = Double(p[i + 2]), l = (0.3 * r + 0.59 * e + 0.11 * b) / a
                    // Blacks lifted and whites held back a touch, the way film does.
                    let n = g[row + x % side] * (0.014 + 0.1 * l * (1 - l)) * a + 0.022 * a
                    p[i] = UInt8(max(0, min(a, r * 0.97 + n + 0.006 * a))); p[i + 1] = UInt8(max(0, min(a, e * 0.97 + n)))
                    p[i + 2] = UInt8(max(0, min(a, b * 0.97 + n - 0.006 * a)))
                }
            }
        }
        return c.makeImage()
    }
}

/// Reels, shared by every list they appear in.
@MainActor enum Reels {
    private static let cache: NSCache<NSString, Reel> = {
        let c = NSCache<NSString, Reel>(); c.totalCostLimit = 120_000_000; return c
    }()
    /// Off. On a small face it looked like dirt.
    private static func grainy(_ f: Flip) -> Bool { false }
    private static func key(_ f: Flip, _ k: Double) -> NSString? { f.file.map { "\($0) \(k) \(grainy(f))" as NSString } }
    /// How much of the sheet's size a picture this wide needs, in steps where every frame is a whole number of dots.
    static func scale(_ width: CGFloat) -> Double { width <= 46 ? 0.4 : width <= 72 ? 0.6 : width <= 104 ? 0.8 : 1 }
    static func ready(_ f: Flip, _ k: Double) -> Reel? { key(f, k).flatMap(cache.object) }
    /// Any size that's already there. A soft face beats a hole in the page.
    static func any(_ f: Flip) -> Reel? { [1, 0.8, 0.6, 0.4].lazy.compactMap { ready(f, $0) }.first }
    nonisolated private static func make(_ d: Data, _ n: Int, _ k: Double, _ grain: Bool) -> Reel? {
        Flip.sheet(d, count: n, scale: k).map { Reel(grain ? Grain.on($0) ?? $0 : $0, count: n) }
    }
    private static func keep(_ r: Reel?, _ f: Flip, _ k: Double) -> Reel? {
        if let r, let id = key(f, k) { cache.setObject(r, forKey: id, cost: r.sheet.width * r.sheet.height * 4) }; return r
    }
    static func load(_ f: Flip, _ k: Double, _ store: Store) async -> Reel? {
        if let r = ready(f, k) { return r }; guard let d = f.file.flatMap(store.raw) else { return nil }; let n = f.count, g = grainy(f)
        return keep(await Task.detached(priority: .userInitiated) { make(d, n, k, g) }.value, f, k)
    }
    /// At once, for pictures of a page.
    static func now(_ f: Flip, _ k: Double, _ store: Store) -> Reel? {
        ready(f, k) ?? keep(f.file.flatMap(store.raw).flatMap { make($0, f.count, k, grainy(f)) }, f, k)
    }
}

/// Plays a moving picture, there and back, for as long as it's on the screen.
struct FlipView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.still) private var still
    let flip: Flip
    /// How wide it's shown, which decides how sharp it has to be.
    var width: CGFloat
    @State private var reel: Reel?
    private struct Key: Hashable { let f: UUID?, k: Double }
    var body: some View {
        let k = Reels.scale(width), r = still ? Reels.now(flip, k, store) : Reels.ready(flip, k) ?? reel ?? Reels.any(flip)
        Group {
            if still, let i = r?.first {
                Image(decorative: i, scale: 1).resizable().interpolation(.high)
            } else if let r {
                Projector(reel: r, late: Double(flip.file?.uuid.0 ?? 0) / 30, calm: calm || store.data.stillFaces == true)
            } else {
                Color.clear
            }
        }.task(id: Key(f: flip.file, k: k)) { reel = await Reels.load(flip, k, store) }.allowsHitTesting(false)
    }
}

/// The screen itself turns the frames, so they keep going whatever the app is busy with, and a list full of faces costs next to nothing.
struct Projector: UIViewRepresentable {
    let reel: Reel; var late = 0.0, calm = false
    final class Screen: UIView {
        var reel: Reel?, late = 0.0, calm = false
        func show(_ r: Reel, _ l: Double, _ c: Bool) {
            guard r !== reel || c != calm else { return }; reel = r; late = l; calm = c
            CATransaction.begin(); CATransaction.setDisableActions(true); layer.contents = r.sheet
            layer.contentsRect = r.at(r.path.first ?? 0); CATransaction.commit(); play()
        }
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { play() } }
        private func play() {
            layer.removeAnimation(forKey: "play"); guard let r = reel, r.path.count > 1, !calm else { return }
            let a = CAKeyframeAnimation(keyPath: "contentsRect"), n = r.path.count
            a.values = r.path.map { NSValue(cgRect: r.at($0)) }; a.keyTimes = (0...n).map { NSNumber(value: Double($0) / Double(n)) }
            a.calculationMode = .discrete; a.duration = Double(n) / Flip.pace(r.count); a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            // Everyone is at a different moment, but the same person is at the same one everywhere.
            a.timeOffset = (CACurrentMediaTime() + late).truncatingRemainder(dividingBy: a.duration)
            layer.add(a, forKey: "play")
        }
    }
    func makeUIView(context: Context) -> Screen {
        let v = Screen(); v.isUserInteractionEnabled = false; v.layer.minificationFilter = .trilinear; return v
    }
    func updateUIView(_ v: Screen, context: Context) { v.show(reel, late, calm) }
    func sizeThatFits(_ p: ProposedViewSize, uiView: Screen, context: Context) -> CGSize? { p.replacingUnspecifiedDimensions() }
}
