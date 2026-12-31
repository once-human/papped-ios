import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import Vision

extension Scissors {
    /// Cuts out whatever stands out in a photo: a person, a dog, a shoe. Then it's trimmed, and given a paper edge.
    static func sticker(_ u: UIImage) -> Data? { lift(u).flatMap { edged($0) } }
    /// The same, before it gets an edge.
    static func lift(_ u: UIImage) -> CGImage? {
        let o = UIGraphicsImageRendererFormat(); o.scale = 1; o.opaque = false
        let long = max(u.size.width, u.size.height), k = min(1, 1200 / long),
            size = CGSize(width: u.size.width * k, height: u.size.height * k)
        guard size.width > 20, size.height > 20,
            let g = UIGraphicsImageRenderer(size: size, format: o).image(actions: { _ in u.draw(in: CGRect(origin: .zero, size: size)) })
                .cgImage
        else { return nil }
        let look = VNGenerateForegroundInstanceMaskRequest(), hand = VNImageRequestHandler(cgImage: g)
        try? hand.perform([look])
        guard let r = look.results?.first, !r.allInstances.isEmpty,
            let b = try? r.generateMaskedImage(ofInstances: r.allInstances, from: hand, croppedToInstancesExtent: true)
        else { return nil }
        return CIContext().createCGImage(CIImage(cvPixelBuffer: b), from: CIImage(cvPixelBuffer: b).extent)
    }
    /// The middle of a photo in a circle, or all of it with round corners.
    static func shaped(_ u: UIImage, round: Bool) -> CGImage? {
        let side = min(u.size.width, u.size.height), k = min(1, 900 / max(u.size.width, u.size.height)),
            o = UIGraphicsImageRendererFormat()
        ; o.scale = 1; o.opaque = false
        let size = round ? CGSize(width: side * k, height: side * k) : CGSize(width: u.size.width * k, height: u.size.height * k);
        guard size.width > 10 else { return nil }
        return UIGraphicsImageRenderer(size: size, format: o).image { _ in
            let r = CGRect(origin: .zero, size: size);
            (round ? UIBezierPath(ovalIn: r) : UIBezierPath(roundedRect: r, cornerRadius: size.width * 0.06)).addClip()
            u.draw(
                in: CGRect(
                    x: (size.width - u.size.width * k) / 2, y: (size.height - u.size.height * k) / 2.6, width: u.size.width * k,
                    height: u.size.height * k))
        }.cgImage
    }
    /// Words across the bottom, then packed the way stickers are kept.
    static func finish(_ g: CGImage, _ t: String, _ ink: Color) -> Data? {
        let white = UIColor(red: 0.985, green: 0.98, blue: 0.965, alpha: 1)
        guard !t.isEmpty, let f = UIFont(name: "ReenieBeanie", size: t.count > 14 ? 74 : 104) else { return UIImage(cgImage: g).heicData() }
        let o = UIGraphicsImageRendererFormat(); o.scale = 1; o.opaque = false; let c = Flip.cell, p = NSMutableParagraphStyle();
        p.alignment = .center; p.lineHeightMultiple = 0.72
        return UIGraphicsImageRenderer(size: c, format: o).image { _ in
            UIImage(cgImage: g).draw(in: CGRect(origin: .zero, size: c))
            for w in [22.0, -3] {
                let s = NSAttributedString(
                    string: t,
                    attributes: [
                        .font: f, .paragraphStyle: p, .foregroundColor: w > 0 ? white : UIColor(ink),
                        .strokeColor: w > 0 ? white : UIColor(ink), .strokeWidth: w,
                    ])
                let h = s.boundingRect(with: CGSize(width: c.width - 30, height: 300), options: .usesLineFragmentOrigin, context: nil)
                    .height
                s.draw(
                    with: CGRect(x: 15, y: c.height - h - 14, width: c.width - 30, height: h), options: .usesLineFragmentOrigin,
                    context: nil)
            }
        }.heicData()
    }
    /// Something you wrote, in your own words and a pen.
    static func written(_ t: String, _ ink: Color) -> Data? {
        guard let f = UIFont(name: "ReenieBeanie", size: 150) ?? UIFont(name: "Reenie Beanie", size: 150) else { return nil }
        let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineHeightMultiple = 0.72
        let s = NSAttributedString(
            string: t,
            attributes: [.font: f, .foregroundColor: UIColor(ink), .paragraphStyle: p, .strokeWidth: -3, .strokeColor: UIColor(ink)])
        let r = s.boundingRect(with: CGSize(width: 620, height: 1200), options: .usesLineFragmentOrigin, context: nil).insetBy(
            dx: -24, dy: -24)
        let o = UIGraphicsImageRendererFormat(); o.scale = 1; o.opaque = false
        return UIGraphicsImageRenderer(size: r.size, format: o).image { _ in
            s.draw(with: CGRect(x: 24, y: 24, width: r.width - 48, height: r.height - 48), options: .usesLineFragmentOrigin, context: nil)
        }.cgImage.flatMap { edged($0) }
    }
    /// Fits a cut-out into one frame, with a white edge the way a sticker has.
    private static func edged(_ g: CGImage) -> Data? {
        edge(g, UIColor(red: 0.985, green: 0.98, blue: 0.965, alpha: 1)).flatMap { UIImage(cgImage: $0).heicData() }
    }
    static func edge(_ g: CGImage, _ colour: UIColor?) -> CGImage? {
        let c = Flip.cell, all = CGRect(origin: .zero, size: c), room = c.width - 44, tall = c.height - 44
        let k = min(room / CGFloat(g.width), tall / CGFloat(g.height)), w = CGFloat(g.width) * k, h = CGFloat(g.height) * k
        let i = CIImage(cgImage: g).transformed(by: .init(scaleX: k, y: k)).transformed(
            by: .init(translationX: (c.width - w) / 2, y: (c.height - h) / 2)
        )
        .composited(over: CIImage(color: .clear)).cropped(to: all)
        guard let colour else { return CIContext().createCGImage(i, from: all) }
        let wide = CIFilter.morphologyMaximum(); wide.radius = 11
        // Only how solid it is, not what colour.
        wide.inputImage = i.applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 1), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            ]
        ).clampedToExtent()
        guard let m = wide.outputImage?.applyingGaussianBlur(sigma: 2.4).cropped(to: all) else { return nil }
        let paper = CIImage(color: CIColor(color: colour)).cropped(to: all)
        let on = CIFilter.blendWithAlphaMask(); on.inputImage = paper; on.backgroundImage = CIImage(color: .clear).cropped(to: all)
        on.maskImage = m.applyingFilter(
            "CIColorMatrix",
            parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 5), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: -2)]
        ).applyingFilter("CIColorClamp")
        return on.outputImage.flatMap { CIContext().createCGImage(i.composited(over: $0), from: all) }
    }
}

extension Store {
    /// Yours, newest first. There's no limit.
    var stickers: [Flip] { data.stickers ?? [] }
    @discardableResult func addSticker(_ d: Data, count: Int = 1) -> Flip? {
        let id = UUID(); guard Flip.frames(d, count: count, small: true) != nil, write(d, id) else { return nil }
        let f = Flip(cut: id, count: count, back: .none, sticker: true); data.stickers = [f] + stickers; return f
    }
    func peel(_ f: Flip) { data.stickers = stickers.filter { $0 != f }; f.cut.map(scrap) }
}
