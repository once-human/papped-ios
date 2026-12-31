import SwiftUI

/// The menu's icons. They aren't symbols: they're small things cut out of the same paper as the rest of Papped, and most of them are real.
/// Home is a print of the newest photo, Friends are two of your friends, and You is you.
@MainActor enum MenuIcon {
    private static var made: [String: UIImage] = [:]
    private static let size = CGSize(width: 38, height: 32)
    private static func keep(_ key: String, _ on: Bool, _ draw: (CGContext) -> Void) -> UIImage {
        let k = key + (on ? "+" : ""); if let i = made[k] { return i }
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = false
        let i = UIGraphicsImageRenderer(size: size, format: f).image { r in
            let c = r.cgContext
            // Where you are is picked up off the table a little.
            c.translateBy(x: size.width / 2, y: size.height / 2); if on { c.scaleBy(x: 1.08, y: 1.08) }; draw(c)
        }.withRenderingMode(.alwaysOriginal)
        if made.count > 40 { made = [:] }; made[k] = i; return i
    }
    /// The app's own paper, over whatever has been drawn inside `p`.
    private static func grain(_ c: CGContext, _ p: UIBezierPath) {
        guard let g = UIImage(named: "paper") else { return }; let b = p.bounds
        c.saveGState(); p.addClip(); g.draw(in: b.insetBy(dx: -b.width * 0.9, dy: -b.height * 1.6), blendMode: .hardLight, alpha: 0.8);
        c.restoreGState()
    }
    private static func paper(_ c: CGContext, _ p: UIBezierPath, _ colour: Color, _ lift: CGFloat = 1.6) {
        c.saveGState();
        c.setShadow(offset: CGSize(width: 0, height: 0.8), blur: lift, color: UIColor.black.withAlphaComponent(0.42).cgColor)
        UIColor(colour).setFill(); p.fill(); c.restoreGState()
    }
    private static func turned(_ c: CGContext, _ d: Double, x: CGFloat = 0, y: CGFloat = 0, _ f: () -> Void) {
        c.saveGState(); c.translateBy(x: x, y: y); c.rotate(by: d * .pi / 180); f(); c.restoreGState()
    }
    /// A photo in a white frame, 20 by 25.
    private static func print(_ c: CGContext, _ inside: (CGRect) -> Void) {
        let all = UIBezierPath(roundedRect: CGRect(x: -10.5, y: -13, width: 21, height: 26), cornerRadius: 1),
            r = CGRect(x: -8.7, y: -11.2, width: 17.4, height: 18.6)
        paper(c, all, .card); c.saveGState(); UIBezierPath(rect: r).addClip(); inside(r); c.restoreGState(); grain(c, all)
    }
    private static func fill(_ u: UIImage, _ r: CGRect, x: Double = 0.5, y: Double = 0.35) {
        let k = max(r.width / u.size.width, r.height / u.size.height), w = u.size.width * k, h = u.size.height * k
        u.draw(in: CGRect(x: r.minX + (r.width - w) * x, y: r.minY + (r.height - h) * y, width: w, height: h))
    }
    private static func face(_ f: Flip?, _ name: String, _ s: Store, _ r: CGRect) {
        let back =
            f.map { $0.back == .none || $0.back == .room ? Flip.Back.of(name).color ?? .envelope : $0.paper(name) } ?? Flip.Back.of(name)
            .color ?? .envelope
        UIColor(back).setFill(); UIRectFill(r)
        if let f, let g = Reels.now(f, 0.4, s)?.first {
            let w = r.width * 1.3; UIImage(cgImage: g).draw(in: CGRect(x: r.midX - w / 2, y: r.minY + 0.5, width: w, height: w * 1.25))
        } else if let font = UIFont(name: "ReenieBeanie", size: r.height * 1.05) {
            let
                t = NSAttributedString(
                    string: String(name.prefix(1)),
                    attributes: [.font: font, .foregroundColor: UIColor([.red, .blue].contains(Flip.Back.of(name)) ? Color.card : .ink)]),
                b = t.size()
            t.draw(at: CGPoint(x: r.midX - b.width / 2, y: r.midY - b.height / 2))
        }
    }

    /// Two prints. The one on top is the newest photo in your feed.
    static func home(_ s: Store, _ on: Bool) -> UIImage {
        let p = s.feed.first, u = p.flatMap { p in p.asset.flatMap { UIImage(named: $0) } ?? p.file.flatMap(s.thumb) }
        return keep("home\(p?.id.uuidString ?? "")", on) { c in
            turned(c, -13, x: -3.5, y: 0.5) {
                print(c) {
                    UIColor(Color.envelope).setFill(); UIRectFill($0)
                }
            }
            turned(c, 7, x: 3, y: 0) {
                print(c) { r in
                    UIColor(Color.flashRed).setFill(); UIRectFill(r); if let u { fill(u, r, x: p?.x ?? 0.5, y: p?.y ?? 0.35) }
                }
            }
        }
    }
    /// The two friends you talk to most.
    static func friends(_ s: Store, _ on: Bool) -> UIImage {
        let f = Array(s.closest.prefix(2)), key = f.map { "\($0.id)\($0.flip?.file?.uuidString ?? "")" }.joined()
        return keep("friends" + key, on) { c in
            turned(c, 10, x: 7.6, y: -0.8) { print(c) { face(f.last?.flip, f.count > 1 ? f[1].name : "B", s, $0) } }
            turned(c, -7, x: -7, y: 0.8) { print(c) { face(f.first?.flip, f.first?.name ?? "A", s, $0) } }
        }
    }
    /// A moon cut out of yellow paper, and a star that got away.
    static func nights(_ on: Bool) -> UIImage {
        keep("nights", on) { c in
            turned(c, -18, x: -1.5) {
                let p = UIBezierPath();
                p.addArc(withCenter: .zero, radius: 12.8, startAngle: -.pi * 0.36, endAngle: .pi * 0.36, clockwise: false)
                let a = CGPoint(x: 12.8 * cos(.pi * 0.36), y: 12.8 * sin(.pi * 0.36)), at = CGPoint(x: 8.2, y: 0),
                    r = hypot(a.x - at.x, a.y - at.y)
                p.addArc(
                    withCenter: at, radius: r, startAngle: atan2(a.y - at.y, a.x - at.x), endAngle: atan2(-a.y - at.y, a.x - at.x),
                    clockwise: true)
                p.close(); paper(c, p, Color(red: 0.98, green: 0.74, blue: 0.16)); grain(c, p)
            }
            turned(c, 12, x: 9.6, y: -4.6) {
                let p = UIBezierPath()
                for i in 0..<10 {
                    let r = i % 2 == 0 ? 5.4 : 2.4, t = Double(i) / 10 * 2 * .pi - .pi / 2, q = CGPoint(x: r * cos(t), y: r * sin(t));
                    i == 0 ? p.move(to: q) : p.addLine(to: q)
                }
                p.close(); p.lineJoinStyle = .round; paper(c, p, .flashRed); grain(c, p)
            }
        }
    }
    static func you(_ s: Store, _ on: Bool) -> UIImage {
        let f = s.data.flip
        return keep("you\(f?.file?.uuidString ?? s.data.name)\(f.map { "\($0.back)" } ?? "")", on) { c in
            turned(c, 4) { print(c) { face(f, s.data.name, s, $0) } }
        }
    }
    /// The red one you throw away when the film's finished.
    static func camera() -> UIImage {
        keep("camera", false) { c in
            turned(c, -5) {
                let knob = UIBezierPath(roundedRect: CGRect(x: -12, y: -12.2, width: 6.5, height: 5), cornerRadius: 1.4);
                paper(c, knob, Color(white: 0.16), 1)
                let b = UIBezierPath(roundedRect: CGRect(x: -15.5, y: -9.6, width: 31, height: 21.2), cornerRadius: 3.2);
                paper(c, b, .flashRed, 2)
                c.saveGState(); b.addClip(); UIColor(Color.card).setFill(); UIRectFill(CGRect(x: -16, y: 5.2, width: 32, height: 2.4));
                c.restoreGState(); grain(c, b)
                // The flash, still warm.
                let f = UIBezierPath(roundedRect: CGRect(x: 5.4, y: -7.4, width: 8, height: 5.4), cornerRadius: 1.1)
                c.saveGState(); c.setShadow(offset: .zero, blur: 3.4, color: UIColor.white.cgColor); UIColor(white: 1, alpha: 1).setFill();
                f.fill(); c.restoreGState()
                UIColor(white: 0.62, alpha: 1).setStroke(); f.lineWidth = 0.7; f.stroke()
                let l = UIBezierPath(ovalIn: CGRect(x: -9.6, y: -7.2, width: 15.4, height: 15.4)); paper(c, l, Color(white: 0.86), 1.2)
                UIColor(white: 0.07, alpha: 1).setFill(); UIBezierPath(ovalIn: CGRect(x: -7.7, y: -5.3, width: 11.6, height: 11.6)).fill()
                let g = CGGradient(
                    colorsSpace: nil,
                    colors: [
                        UIColor(red: 0.42, green: 0.52, blue: 0.75, alpha: 1).cgColor,
                        UIColor(red: 0.05, green: 0.06, blue: 0.13, alpha: 1).cgColor,
                    ] as CFArray,
                    locations: [0, 1])!
                c.saveGState(); UIBezierPath(ovalIn: CGRect(x: -5.6, y: -3.2, width: 7.4, height: 7.4)).addClip()
                c.drawRadialGradient(
                    g, startCenter: CGPoint(x: -3.2, y: -1.6), startRadius: 0, endCenter: CGPoint(x: -1.9, y: 0.5), endRadius: 4.6,
                    options: .drawsAfterEndLocation)
                c.restoreGState(); UIColor.white.withAlphaComponent(0.95).setFill();
                UIBezierPath(ovalIn: CGRect(x: -4.4, y: -2.4, width: 1.9, height: 1.5)).fill()
            }
        }
    }
}

#if DEBUG
    /// Things that normally come up from the bottom, laid flat.
    struct SheetSheet: View {
        @Environment(Store.self) private var store
        let which: String
        var body: some View {
            Group {
                switch which {
                case "flat-write": NowWriter()
                case "flat-read": if let n = store.nows.first(where: { $0.now.file != nil }) { NowReader(friend: n.friend, now: n.now) }
                case "flat-react": Reactor { _ in }
                case "flat-send": SendSheet { _ in }
                default: if let p = store.feed.first(where: { store.isMine($0) }) ?? store.feed.first { TagSheet(pap: p) }
                }
            }.padding(.top, 40).frame(maxWidth: .infinity, maxHeight: .infinity).background {
                Color.paper.overlay { Paper() }.ignoresSafeArea()
            }
        }
    }
    /// The menu's icons, large, and at the size they really are.
    struct IconSheet: View {
        @Environment(Store.self) private var store
        var body: some View {
            let all = [false, true].map { on in
                [MenuIcon.home(store, on), MenuIcon.friends(store, on), MenuIcon.nights(on), MenuIcon.you(store, on), MenuIcon.camera()]
            }
            VStack(spacing: 18) {
                LazyVGrid(columns: [GridItem(), GridItem()], spacing: 14) {
                    ForEach(0..<5, id: \.self) { i in Image(uiImage: all[0][i]).resizable().scaledToFit().frame(height: 170) }
                }
                ForEach(0..<2, id: \.self) { r in HStack(spacing: 34) { ForEach(0..<5, id: \.self) { i in Image(uiImage: all[r][i]) } } }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.93))
        }
    }
#endif
