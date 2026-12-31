import SwiftUI

/// Something a person flagged. Kept on this phone.
struct Report: Codable, Hashable, Identifiable {
    enum Reason: String, Codable, CaseIterable {
        case fake, pretend, consent, sexual, hate, threat, minor
        var name: String {
            switch self {
            case .fake: "It’s AI, or not a real photo";
            case .pretend: "They’re pretending to be somebody";
            case .threat: "It’s a threat, or I don’t feel safe";
            case .consent: "I didn’t agree to this";
            case .sexual: "Nudity or sexual content";
            case .hate: "Bullying or hate";
            case .minor: "It shows someone under 18"
            }
        }
    }
    var id = UUID(); var date = Date(); var reason: Reason; var about: String; var ref: String
    /// Who it's about, what they wrote, and a copy of the photo until it has been sent.
    var whom: String?, words: String?, photo: UUID?, sent: Bool?
    /// What sort of thing it is, and where the locked original is, so it can be checked and hidden for everybody.
    var kind: String?, blob: Blob?
}

/// Report first, then decide about the person. The thing itself disappears straight away.
struct Reporting: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var on: Bool
    let friend: Friend?
    let about: String
    let ref: String
    var words: String?
    var kind = "account"
    /// The id of whoever wrote it, when they aren't a friend.
    var whom: String?
    var photo: UUID?
    var remove: () -> Void
    var cancel: () -> Void = {}
    @State private var after = false
    func body(content: Content) -> some View {
        content
            .confirmationDialog("What’s wrong with it?", isPresented: $on, titleVisibility: .visible) {
                ForEach(Report.Reason.allCases, id: \.self) { r in
                    Button(r.name) {
                        store.file(
                            Report(reason: r, about: about, ref: ref, whom: friend?.id ?? whom, words: words, kind: kind), photo: photo);
                        after = true
                    }
                }
            } message: {
                Text(
                    friend?.id ?? whom == nil
                        ? "It disappears from your iPhone. \(about) isn’t told."
                        : "It disappears from your iPhone, and a person at Papped looks at it. \(about) isn’t told.")
            }
            .onChange(of: on) { _, o in if !o, !after { cancel() } }.feel(after, on: .done)
            .alert("Reported", isPresented: $after) {
                if let friend {
                    Button("Block \(friend.name) too", role: .destructive) {
                        remove(); store.block(friend)
                    }
                }
                Button("Done", role: .cancel) { remove() }
            } message: {
                Text(
                    friend == nil
                        ? "It’s gone from this iPhone." : "Blocking also removes everything they’ve sent. They can’t find you or reach you."
                )
            }
    }
}

/// Plain answers, in the order people ask them.
struct RealScreen: View {
    @Environment(\.screen) private var screen
    private let rules: [(String, String)] = [
        ("One person, one account.", "You text us from your own number, so nobody can open a second account on it or use somebody else’s."),
        (
            "A real face.",
            "The face check asks for movements in an order nobody can guess and looks for depth, so holding up a photo or a screen is very hard to get away with."
        ),
        (
            "Nobody can borrow yours.",
            "Your picture is compared with your own face, on your iPhone. The photo from the face check is never shown to anyone."
        ),
        (
            "Your name needs your yes.",
            "If someone puts your name on a photo, nobody else sees it until you agree. You can also take the photo down yourself."
        ),
        (
            "Numbers that mean something.",
            "\u{201C}Papped by\u{201D} counts different people who photographed someone, once each, and only when both agreed. There’s nothing to buy."
        ),
        (
            "Taken in Papped.",
            "Photos from the camera in this app say so. Photos from your gallery are welcome too. They just don’t get the mark."
        ),
        ("Found a fake?", "Report it from the menu on any post, comment or profile."),
    ]
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    Text("How we keep\nit real.").font(.fig(54)).tracking(-2.4).lineHeight(.multiple(factor: 0.98)).padding(
                        .top, screen.top + 58)
                    ForEach(rules, id: \.0) { t, s in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t).font(.fig(28)).tracking(-0.6); Text(s).font(.fig(18, .regular)).foregroundStyle(Color.soft)
                        }.floatIn()
                    }
                    Text(
                        "Nobody can promise zero fakes. We make them slow, lonely and pointless."
                    ).font(.pen(31)).foregroundStyle(Color.pencil).floatIn()
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 70)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).onPaper()
        } glass: {
            EmptyView()
        }
    }
}
