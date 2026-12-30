import SwiftUI

extension Color {
    static let paper = Color(red: 0.953, green: 0.937, blue: 0.902)
    static let card = Color(red: 0.984, green: 0.976, blue: 0.953)
    static let ink = Color(red: 0.098, green: 0.09, blue: 0.086)
    static let soft = Color(red: 0.384, green: 0.357, blue: 0.329)
    static let film = Color(red: 0.078, green: 0.063, blue: 0.055)
    static let flashRed = Color(red: 0.851, green: 0.169, blue: 0.11)
    static let pencil = Color(red: 0.725, green: 0.133, blue: 0.078)
    static let envelope = Color(red: 0.949, green: 0.714, blue: 0.196)
}
extension Font {
    static func fig(_ s: CGFloat, _ w: Font.Weight = .medium) -> Font { .custom("Figtree", size: s).weight(w) }
    static func pen(_ s: CGFloat) -> Font { .custom("ReenieBeanie", size: s) }
}
extension Animation {
    /// One quiet curve for everything. Nothing bounces.
    static let settle = Animation.timingCurve(0.3, 0, 0.1, 1, duration: 0.75)
    static let wind = Animation.timingCurve(0.55, 0, 0.15, 1, duration: 1.05)
}

/// The real sheet of paper, laid over whatever is printed on it. Glass always goes above this.
struct Paper: View {
    var strength = 0.72
    var body: some View {
        Color.clear.overlay { Image("paper").resizable().scaledToFill() }.clipped()
            .blendMode(.hardLight).opacity(strength).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The same paper for live video, where blending doesn't work: only its ridges, see-through everywhere else.
struct Ridges: View {
    var body: some View {
        Color.clear.overlay { Image("ridges").resizable().scaledToFill() }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Paper goes over the content. Glass goes over the paper.
///
/// Over live video, use ridges instead. iOS can't blend a layer with the camera's picture, so paper shows as a grey sheet.
struct Page<Content: View, Glass: View>: View {
    var live = false
    @ViewBuilder var content: Content
    @ViewBuilder var glass: Glass
    var body: some View {
        ZStack {
            content
            if live { Ridges().ignoresSafeArea() } else { Paper().ignoresSafeArea() }
            glass
        }
    }
}

/// Draws a photo cropped the way it was placed. Loads a small copy when it is shown small.
struct Photo: View {
    @Environment(Store.self) private var store
    let print: Print
    var body: some View {
        GeometryReader { g in
            if let ui = print.asset.flatMap({ UIImage(named: $0) })
                ?? print.file.flatMap({ g.size.width < 230 ? store.thumb($0) : store.image($0) })
            {
                let k = max(g.size.width / ui.size.width, g.size.height / ui.size.height) * print.zoom
                let w = ui.size.width * k, h = ui.size.height * k
                Image(uiImage: ui).resizable().frame(width: w, height: h)
                    .offset(x: (g.size.width - w) * print.focus.x, y: (g.size.height - h) * print.focus.y)
            } else {
                Color.film
            }
        }
        .clipped().contentShape(Rectangle())
    }
}

/// A print with a white border and a handwritten caption.
struct PrintCard: View {
    let print: Print
    let height: CGFloat
    var pen: CGFloat = 30
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Photo(print: print).frame(height: height)
            Text(print.caption).font(.pen(pen)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 5)
                .frame(height: pen * 1.75)
        }
        .padding([.horizontal, .top], 10).background(Color.card)
        .shadow(color: .ink.opacity(0.28), radius: 1, y: 1).shadow(color: .ink.opacity(0.22), radius: 12, y: 8)
    }
}

/// A grease-pencil ring, drawn the way you would mark a contact sheet.
struct Ring: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var q = Path(); q.move(to: p(0.59, 0.07))
        q.addCurve(to: p(0.05, 0.52), control1: p(0.26, 0.02), control2: p(0.04, 0.24))
        q.addCurve(to: p(0.63, 0.93), control1: p(0.06, 0.8), control2: p(0.31, 0.96))
        q.addCurve(to: p(0.94, 0.34), control1: p(0.98, 0.9), control2: p(0.99, 0.59))
        q.addCurve(to: p(0.38, 0.11), control1: p(0.88, 0.06), control2: p(0.61, 0.03))
        return q
    }
}
struct GreaseRing: View {
    let on: Bool
    var width: CGFloat = 4
    var body: some View {
        Ring().trim(from: 0, to: on ? 1 : 0).stroke(
            Color(red: 0.93, green: 0.23, blue: 0.16), style: .init(lineWidth: width, lineCap: .round)
        )
        .opacity(on ? 0.95 : 0).animation(on ? .easeInOut(duration: 0.55) : .easeOut(duration: 0.2), value: on).allowsHitTesting(false)
    }
}

/// Sprocket holes.
struct Holes: View {
    var phase: CGFloat = 0
    var body: some View {
        Canvas { c, s in
            var x = phase.truncatingRemainder(dividingBy: 21) - 21
            while x < s.width + 21 {
                c.fill(
                    Path(roundedRect: CGRect(x: x + 6, y: s.height / 2 - 5, width: 10, height: 10), cornerRadius: 1.5), with: .color(.paper)
                ); x += 21
            }
        }.frame(height: 18).accessibilityHidden(true)
    }
}

/// Things arrive the way a photograph does: out of light, in place.
struct Expose: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.still) private var still
    @State private var on = false
    let delay: Double
    func body(content: Content) -> some View {
        content.opacity(on || calm || still ? 1 : 0).brightness(on || calm || still ? 0 : 0.3)
            .onAppear { withAnimation(.easeInOut(duration: 0.9).delay(delay)) { on = true } }
    }
}
extension View {
    func expose(_ delay: Double = 0) -> some View { modifier(Expose(delay: delay)) }
    /// Prints come up slightly under-exposed as they enter the page.
    func burnIn() -> some View {
        scrollTransition(.interactive(timingCurve: .easeInOut), axis: .vertical) { v, p in
            v.opacity(1 - abs(p.value) * 0.55).brightness(max(0, p.value) * 0.12)
        }
    }
}
/// The one solid button.
struct InkButton: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.fig(18)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 58).background(Color.ink, in: Capsule())
            .opacity(c.isPressed ? 0.75 : 1).animation(.easeOut(duration: 0.2), value: c.isPressed)
    }
}

/// The real size of the phone, measured once at the root.
struct Screen: Equatable { var size = CGSize(width: 393, height: 852); var top: CGFloat = 59; var bottom: CGFloat = 34 }
extension EnvironmentValues {
    @Entry var screen = Screen()
    /// True when a page is being drawn for export or as a small cover: no motion, no loading in.
    @Entry var still = false
    @Entry var ns: Namespace.ID?
}

/// Text and clippings drift in softly as you reach them, like something laid on a desk.
struct Float: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.still) private var still
    @State private var on = false
    var delay = 0.0
    var x: CGFloat = 0
    var y: CGFloat = 30
    var turn = 0.0
    func body(content: Content) -> some View {
        let ok = on || calm || still
        content.opacity(ok ? 1 : 0).blur(radius: ok ? 0 : 7).offset(x: ok ? 0 : x, y: ok ? 0 : y).rotationEffect(.degrees(ok ? 0 : turn))
            .onScrollVisibilityChange(threshold: 0.12) { v in
                if v, !on { withAnimation(.timingCurve(0.16, 0.7, 0.1, 1, duration: 1.25).delay(delay)) { on = true } }
            }
    }
}
extension View {
    /// Lays a full-screen page against the real edges of the phone without pushing anything else around.
    func physical() -> some View { Color.clear.overlay(alignment: .top) { self }.ignoresSafeArea().ignoresSafeArea(.keyboard) }
    func floatIn(_ delay: Double = 0, x: CGFloat = 0, y: CGFloat = 30, turn: Double = 0) -> some View {
        modifier(Float(delay: delay, x: x, y: y, turn: turn))
    }
    func zoomFrom(_ id: String) -> some View { modifier(ZoomFrom(id: id)) }
    func zoomTo(_ id: String) -> some View { modifier(ZoomTo(id: id)) }
}
struct ZoomFrom: ViewModifier {
    @Environment(\.ns) private var ns; let id: String
    func body(content: Content) -> some View { if let ns { content.matchedTransitionSource(id: id, in: ns) } else { content } }
}
struct ZoomTo: ViewModifier {
    @Environment(\.ns) private var ns; let id: String
    func body(content: Content) -> some View { if let ns { content.navigationTransition(.zoom(sourceID: id, in: ns)) } else { content } }
}

extension Ink {
    var color: Color {
        switch self {
        case .red: .flashRed;
        case .yellow: .envelope;
        case .white: .card;
        case .black: .ink;
        case .blue: Color(red: 0.16, green: 0.34, blue: 0.86);
        case .pink: Color(red: 0.96, green: 0.5, blue: 0.62)
        }
    }
}
extension Tone {
    var color: Color {
        switch self {
        case .paper: .paper;
        case .red: Color(red: 0.8, green: 0.15, blue: 0.09);
        case .yellow: .envelope;
        case .black: .film
        }
    }
    var text: Color { self == .paper || self == .yellow ? .ink : .card }
}
