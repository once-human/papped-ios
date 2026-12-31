import CoreMotion
import SwiftUI

extension EnvironmentValues {
    /// How much of the paper shows, from none to all of it.
    @Entry var paper = 0.72
    /// Whether photos are printed on the paper too, or left exactly as they were taken.
    @Entry var printed = false
}

/// A coloured surface with the paper's texture in it. The texture belongs to the surface, so it moves when the surface does,
/// and whatever is put on top, a photo above all, stays clean.
struct Stock: View {
    @Environment(\.still) private var still
    @Environment(\.paper) private var strength
    let colour: Color
    init(_ c: Color) { colour = c }
    var body: some View {
        if strength < 0.05 {
            colour
        } else if still {
            // Pages drawn to a file can't use the phone's own tiling.
            colour.overlay { Paper(strength: strength) }.compositingGroup()
        } else {
            Weave(tile: Mill.tile(UIColor(colour), strength)).contentShape(Rectangle())
        }
    }
}
private struct Weave: UIViewRepresentable {
    let tile: UIImage
    final class Sheet: UIView { var tile: UIImage? }
    func makeUIView(context: Context) -> Sheet { let v = Sheet(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Sheet, context: Context) {
        if v.tile !== tile { v.tile = tile; v.backgroundColor = UIColor(patternImage: tile) }
    }
    func sizeThatFits(_ p: ProposedViewSize, uiView: Sheet, context: Context) -> CGSize? { p.replacingUnspecifiedDimensions() }
}
/// Makes each colour of paper once.
@MainActor enum Mill {
    private static var made: [String: UIImage] = [:]
    private static let sheet = UIImage(named: "paper-tile")
    static var height: CGFloat { (sheet?.size.height ?? 1600) / 2 }
    static func tile(_ c: UIColor, _ k: Double) -> UIImage {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a)
        let key = "\(Int(r * 255)).\(Int(g * 255)).\(Int(b * 255)).\(Int(k * 100))"; if let i = made[key] { return i }
        let s = CGSize(width: (sheet?.size.width ?? 600) / 2, height: height), f = UIGraphicsImageRendererFormat(); f.scale = 2;
        f.opaque = true
        let i = UIGraphicsImageRenderer(size: s, format: f).image { x in
            c.setFill(); x.fill(CGRect(origin: .zero, size: s));
            sheet?.draw(in: CGRect(origin: .zero, size: s), blendMode: .hardLight, alpha: k)
        }
        if made.count > 14 { made = [:] }; made[key] = i; return i
    }
}

/// How far a page has been scrolled, for the sheet behind it and nothing else.
@MainActor @Observable final class Roll {
    var y: CGFloat = 0
    @ObservationIgnored var live = false
}
/// Opens the menu as soon as you start going back up. iOS on its own waits until you're nearly at the top.
///
/// The bar is Apple's own, and so is the way it opens. All this does is touch the small one, the way a thumb would.
/// If a later iOS builds its bar differently there's nothing to touch, and it simply opens at the top.
@MainActor final class MenuBar {
    static let shared = MenuBar()
    private(set) var open = false
    /// It's being touched by us, not by a thumb, so it doesn't mean "take me back to the start".
    private(set) var helping = false
    /// How far it's gone in one direction. A few points, so a resting thumb doesn't make it flicker.
    private var run: CGFloat = 0
    private weak var bar: UITabBar?
    func moved(_ d: CGFloat) {
        run = (d < 0) == (run < 0) ? run + d : d
        if run < -8, !open { open = true; unfold() } else if run > 8, open { open = false }
    }
    func reset() { run = 0; open = false }
    private func unfold() {
        if bar?.window == nil { bar = Self.find() }; guard let bar else { return }
        // Small, it shows one button. Open, it shows all five.
        var seen: [UIControl] = []
        func look(_ v: UIView) {
            guard !v.isHidden, v.alpha > 0.1 else { return }
            if let c = v as? UIControl, c.bounds.width > 20 { seen.append(c) } else { v.subviews.forEach(look) }
        }
        look(bar); guard seen.count == 1 else { return }
        helping = true; seen[0].sendActions(for: .touchUpInside); DispatchQueue.main.async { self.helping = false }
    }
    private static func find() -> UITabBar? {
        func look(_ c: UIViewController?) -> UITabBar? {
            guard let c else { return nil }; if let t = c as? UITabBarController { return t.tabBar }
            for x in c.children { if let b = look(x) { return b } }; return nil
        }
        return look(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first)
    }
}
/// Puts a page on paper, and the paper goes up with the page.
struct OnPaper: ViewModifier {
    let colour: Color
    /// Off where the photos going by are felt instead.
    var grain = true
    @State private var roll = Roll()
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).onScrollPhaseChange { _, p in roll.live = p == .interacting || p == .decelerating }
            .onScrollGeometryChange(for: Spot.self) {
                let y = $0.contentOffset.y + $0.contentInsets.top
                return Spot(
                    y: y, last: y >= $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height - 1)
            } action: { was, now in
                let a = was.y, b = now.y; roll.y = b
                // Springing back from the very end isn't scrolling up.
                if roll.live, !was.last { MenuBar.shared.moved(b - a) }
                guard roll.live, Feel.scrolling else { return }
                // The paper has a grain to it, and an end.
                if a > 2, b <= 0 { Feel.play(.edge) } else if grain, Int(a / 210) != Int(b / 210) { Feel.rub() }
            }.background { Behind(roll: roll, colour: colour).ignoresSafeArea() }
    }
    private struct Spot: Equatable { var y: CGFloat, last: Bool }
    private struct Behind: View {
        let roll: Roll, colour: Color
        var body: some View {
            let h = Mill.height, m = roll.y.truncatingRemainder(dividingBy: h)
            Color.clear.overlay(alignment: .top) {
                GeometryReader { g in Stock(colour).frame(height: g.size.height + h).offset(y: -(m < 0 ? m + h : m)) }
            }.clipped()
        }
    }
}
extension View {
    func onPaper(_ c: Color = .paper, grain: Bool = true) -> some View { modifier(OnPaper(colour: c, grain: grain)) }
    /// Dark enough at the top that the phone's clock has to be white. Knows by itself when it has scrolled away.
    func underClock() -> some View { modifier(UnderClock()) }
}

/// Things that go sideways click as they pass, and stop with a knock.
struct Sideways<C: View>: View {
    var every: CGFloat = 58
    @ViewBuilder var content: C
    @State private var roll = Roll()
    var body: some View {
        ScrollView(.horizontal) { content }.onScrollPhaseChange { _, p in roll.live = p == .interacting || p == .decelerating }
            .onScrollGeometryChange(for: Int.self) {
                $0.contentOffset.x <= 0
                    ? -1 : $0.contentOffset.x + $0.containerSize.width >= $0.contentSize.width ? 9999 : Int($0.contentOffset.x / every)
            } action: { a, b in
                guard roll.live, Feel.scrolling else { return }; if b == -1 || b == 9999 { Feel.play(.edge) } else { Feel.notch(0.12) }
            }
    }
}

/// The phone's own clock and battery: black on paper, white on a photo.
@MainActor enum Clock {
    private static var dark: Set<UUID> = [], ready = false, light = false
    /// Something made of paper is over everything.
    static var covered = false { didSet { apply() } }
    static func set(_ id: UUID, _ on: Bool) { if on { dark.insert(id) } else { dark.remove(id) }; apply() }
    private static func apply() {
        guard
            let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first?.rootViewController }).first
        else { return }
        if !ready {
            // SwiftUI has no way to ask for this, so the page that holds everything is told what to answer.
            ready = true; let c: AnyClass = type(of: root)
            let style: @convention(block) (AnyObject) -> Int = { _ in (Clock.light ? UIStatusBarStyle.lightContent : .darkContent).rawValue
            }
            let child: @convention(block) (AnyObject) -> UIViewController? = { _ in nil }
            class_replaceMethod(c, #selector(getter: UIViewController.preferredStatusBarStyle), imp_implementationWithBlock(style), "q@:")
            class_replaceMethod(c, #selector(getter: UIViewController.childForStatusBarStyle), imp_implementationWithBlock(child), "@@:")
        }
        let now = !covered && !dark.isEmpty; guard now != light || !ready else { root.setNeedsStatusBarAppearanceUpdate(); return }
        light = now; UIView.animate(withDuration: 0.25) { root.setNeedsStatusBarAppearanceUpdate() }
    }
}
private struct UnderClock: ViewModifier {
    @State private var id = UUID()
    @State private var over = false
    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) {
            let f = $0.frame(in: .global); return f.minY < 24 && f.maxY > 44 && f.minX < 60 && f.maxX > 60
        } action: {
            over = $0; Clock.set(id, $0)
        }.onAppear { Clock.set(id, over) }.onDisappear { Clock.set(id, false) }
    }
}

/// Which way the phone is leaning, from -1 to 1 each way, so paper can lean with it. Only runs while something is using it.
@MainActor @Observable final class Sway {
    private(set) var x = 0.0
    private(set) var y = 0.0
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var rest: (Double, Double)?
    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }; rest = nil;
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            // However you're holding it when you arrive is level. That drifts slowly to how you hold it now.
            let r = rest ?? (g.x, g.y); rest = (r.0 + (g.x - r.0) * 0.01, r.1 + (g.y - r.1) * 0.01)
            let a = max(-1, min(1, (g.x - r.0) * 2.4)), b = max(-1, min(1, (g.y - r.1) * 2.4))
            if abs(a - x) + abs(b - y) > 0.002 { x += (a - x) * 0.16; y += (b - y) * 0.16 }
        }
    }
    func stop() {
        motion.stopDeviceMotionUpdates();
        if x != 0 || y != 0 {
            withAnimation(.easeOut(duration: 0.3)) {
                x = 0; y = 0
            }
        }
    }
}
