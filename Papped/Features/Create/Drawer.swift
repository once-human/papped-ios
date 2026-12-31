import Photos
import SwiftUI

/// How far the drawer has been dragged. On its own, so pulling it doesn't redraw anything that isn't moving.
@MainActor @Observable final class Pull {
    /// Points from where it was resting. Up is less than zero.
    var by: CGFloat = 0
    var held = false
    @ObservationIgnored private var notch = 0
    func move(_ y: CGFloat, _ full: CGFloat) {
        if !held { held = true; Feel.warm(); notch = 0 }; by = y
        let n = Int(abs(y) / 26); if n != notch { notch = n; Feel.notch(abs(y) / (full * 0.6)) }
    }
}

/// The drawer of photos under the camera. A little of it always shows. It follows your finger, and it's the same thing all the way up.
struct Drawer<C: View>: View {
    @Environment(Router.self) private var router
    @Environment(Pull.self) private var pull
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    /// How much shows when it's closed. Nothing, when there's no camera behind it.
    let peek: CGFloat
    @ViewBuilder var inside: C
    @State private var ready = false
    @State private var nudge: CGFloat = 0
    var body: some View {
        let rest = screen.size.height - peek, y = router.posting ? max(0, pull.by) : max(0, min(rest + 24, rest + pull.by - nudge)),
            p = rest > 0 ? 1 - min(1, y / rest) : 1
        ZStack(alignment: .top) {
            Stock(.paper)
            if ready || router.posting { inside.opacity(min(1, max(0, p * 3 - 0.35))).allowsHitTesting(router.posting) }
            if peek > 0 { Peeks(open: p, hop: nudge / 74).opacity(1 - min(1, p * 3.4)).allowsHitTesting(!router.posting) }
        }
        .frame(width: screen.size.width, height: screen.size.height)
        .clipShape(.rect(topLeadingRadius: y > 0 ? 26 : 0, topTrailingRadius: y > 0 ? 26 : 0)).shadow(
            color: .black.opacity(0.4 * min(1, y / 40)), radius: 18, y: -4
        )
        .offset(y: y).ignoresSafeArea()
        .gesture(
            peek > 0 && !router.posting
                ? DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { pull.move($0.translation.height, rest) }.onEnded {
                    router.let(go: $0, pull)
                } : nil
        )
        .onTapGesture { if !router.posting { router.showPhotos(pull) } }
        .task {
            // Made just after the camera has opened, so neither has to wait for the other.
            try? await Task.sleep(for: .milliseconds(650)); ready = true
            // Only while you're still learning that it's there.
            let seen = UserDefaults.standard.integer(forKey: "drawer")
            guard peek > 0, !calm, !pull.held, !router.posting, seen < 3 else { return }
            UserDefaults.standard.set(seen + 1, forKey: "drawer")
            // Up, over the edge, and down again. Then once more, lower, the way something with weight in it would.
            Feel.play(.bounce)
            for (up, wait) in [(74.0, 260), (26.0, 190)] {
                withAnimation(.timingCurve(0.15, 0.75, 0.35, 1, duration: Double(wait) / 1000)) { nudge = up };
                try? await Task.sleep(for: .milliseconds(wait))
                if pull.held || router.posting { break }
                withAnimation(.timingCurve(0.6, 0, 0.9, 0.5, duration: Double(wait) / 1000)) { nudge = 0 };
                try? await Task.sleep(for: .milliseconds(wait))
            }
            withAnimation(.settle) { nudge = 0 }
        }
        .accessibilityElement(children: router.posting ? .contain : .ignore).accessibilityLabel("Your photos").accessibilityAddTraits(
            router.posting ? [] : .isButton)
    }
}
@MainActor extension Router {
    /// Finishes what your finger started: by how far it went, or how fast it was going.
    func `let`(go g: DragGesture.Value, _ pull: Pull) {
        let d = g.translation.height, v = g.predictedEndTranslation.height
        if posting ? d > 170 || v > 420 : d < -150 || v < -320 { posting ? hidePhotos(pull) : showPhotos(pull) } else { settle(pull) }
    }
    private static let spring = Animation.spring(duration: 0.46, bounce: 0.14)
    func showPhotos(_ pull: Pull) {
        paths[.make] = []; Feel.play(.open);
        withAnimation(Self.spring) {
            posting = true; pull.by = 0
        }; pull.held = false
    }
    func hidePhotos(_ pull: Pull) {
        Feel.play(.shut);
        withAnimation(Self.spring) {
            posting = false; pull.by = 0
        }; pull.held = false; paths[.make] = []
    }
    private func settle(_ pull: Pull) { withAnimation(Self.spring) { pull.by = 0 }; pull.held = false }
}
/// The camera moves back a little as the drawer comes up over it.
struct Behind: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(Pull.self) private var pull
    @Environment(\.screen) private var screen
    func body(content: Content) -> some View {
        let h = max(1, screen.size.height), p = router.posting ? 1 - max(0, min(1, pull.by / h)) : max(0, min(1, -pull.by / h))
        content.overlay { Color.black.opacity(0.5 * p).ignoresSafeArea().allowsHitTesting(false) }.clipShape(
            Trim(round: 34 * min(1, p * 6))
        ).scaleEffect(1 - 0.07 * p)
    }
}

/// Rounds the corners, but only while the page is being pushed back. The rest of the time nothing is cut off, whatever its size.
private struct Trim: Shape {
    var round: CGFloat
    var animatableData: CGFloat {
        get { round }
        set { round = newValue }
    }
    func path(in r: CGRect) -> Path { round <= 0 ? Path(r.insetBy(dx: -200, dy: -200)) : Path(roundedRect: r, cornerRadius: round) }
}

/// Your newest photos, standing up in the drawer so you can see the tops of them.
private struct Peeks: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    let open: Double
    /// How high the bounce is right now. The photos fan out with it, one after another.
    var hop = 0.0
    @State private var recent: [UIImage] = []
    var body: some View {
        let own = store.data.shots.filter { $0.stage != .roll && !$0.ofMe }.suffix(6).reversed().map(\.id),
            w = (screen.size.width - 28) / 5.4
        VStack(spacing: 9) {
            Capsule().fill(Color.ink.opacity(0.22)).frame(width: 38, height: 5)
            HStack(spacing: -4) {
                ForEach(0..<6, id: \.self) { i in
                    Group {
                        if let u = recent[safe: i] {
                            Image(uiImage: u).resizable().scaledToFill()
                        } else if recent.isEmpty, let id = own[safe: i], let u = store.image(id) {
                            Image(uiImage: u).resizable().scaledToFill()
                        } else {
                            [Color.envelope, .flashRed, Ink.blue.color, Ink.pink.color, .ink, .envelope][i]
                        }
                    }.frame(width: w, height: w * 1.2).clipped().padding([.top, .horizontal], 4).padding(.bottom, 12).background {
                        Stock(.card).shadow(color: .ink.opacity(0.25), radius: 4, y: 2)
                    }.rotationEffect(.degrees([-4, 2.5, -1.5, 3.5, -3, 2][i] * (1 - min(1, open * 4)))).offset(
                        y: [4, 0, 6, 1, 5, 2][i] - open * 40 * Double(6 - i) / 6 - max(0, hop) * [6, 15, 9, 18, 8, 13][i])
                }
            }.fixedSize().frame(width: screen.size.width, alignment: .leading).padding(.leading, 18)
        }.padding(.top, 8).contentShape(Rectangle()).task { recent = await Recent.photos(6) }
    }
}
enum Recent {
    /// The newest photos on the phone, if Papped may see them. Never screenshots.
    static func photos(_ n: Int) async -> [UIImage] {
        let s = PHPhotoLibrary.authorizationStatus(for: .readWrite); guard s == .authorized || s == .limited else { return [] }
        let f = PHFetchOptions(); f.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]; f.fetchLimit = n
        f.predicate = NSPredicate(format: "NOT ((mediaSubtypes & %d) != 0)", PHAssetMediaSubtype.photoScreenshot.rawValue)
        var all: [PHAsset] = [], out: [UIImage] = [];
        PHAsset.fetchAssets(with: .image, options: f).enumerateObjects { a, _, _ in all.append(a) }
        for a in all {
            // Whatever is already on the phone. A peek isn't worth a download.
            let o = PHImageRequestOptions(); o.deliveryMode = .highQualityFormat; o.resizeMode = .fast
            if let u: UIImage = await withCheckedContinuation({ c in
                PHImageManager.default().requestImage(
                    for: a, targetSize: CGSize(width: 220, height: 264), contentMode: .aspectFill, options: o
                ) { u, _ in c.resume(returning: u) }
            }) {
                out.append(u)
            }
        }
        return out
    }
}
