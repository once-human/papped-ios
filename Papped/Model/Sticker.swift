import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import Vision

extension Scissors {
    /// Cuts out whatever stands out in a photo: a person, a dog, a shoe. Then it's trimmed, and given a paper edge.
    static func sticker(_ u: UIImage) -> Data? {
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
        return CIContext().createCGImage(CIImage(cvPixelBuffer: b), from: CIImage(cvPixelBuffer: b).extent).flatMap(edged)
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
        }.cgImage.flatMap(edged)
    }
    /// Fits a cut-out into one frame, with a white edge the way a sticker has.
    private static func edged(_ g: CGImage) -> Data? {
        let c = Flip.cell, all = CGRect(origin: .zero, size: c), room = c.width - 44, tall = c.height - 44
        let k = min(room / CGFloat(g.width), tall / CGFloat(g.height)), w = CGFloat(g.width) * k, h = CGFloat(g.height) * k
        let i = CIImage(cgImage: g).transformed(by: .init(scaleX: k, y: k)).transformed(
            by: .init(translationX: (c.width - w) / 2, y: (c.height - h) / 2)
        )
        .composited(over: CIImage(color: .clear)).cropped(to: all)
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
        let paper = CIImage(color: CIColor(red: 0.985, green: 0.98, blue: 0.965)).cropped(to: all)
        let on = CIFilter.blendWithAlphaMask(); on.inputImage = paper; on.backgroundImage = CIImage(color: .clear).cropped(to: all)
        on.maskImage = m.applyingFilter(
            "CIColorMatrix",
            parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 5), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: -2)]
        ).applyingFilter("CIColorClamp")
        guard let back = on.outputImage, let out = CIContext().createCGImage(i.composited(over: back), from: all) else { return nil }
        return UIImage(cgImage: out).heicData()
    }
}

extension Store {
    /// Yours, newest first. There's no limit.
    var stickers: [Flip] { data.stickers ?? [] }
    @discardableResult func addSticker(_ d: Data) -> Flip? {
        let id = UUID(); guard Flip.frames(d, count: 1, small: true) != nil, write(d, id) else { return nil }
        let f = Flip(cut: id, count: 1, back: .none, sticker: true); data.stickers = [f] + stickers; return f
    }
    func peel(_ f: Flip) { data.stickers = stickers.filter { $0 != f }; f.cut.map(scrap) }
}
