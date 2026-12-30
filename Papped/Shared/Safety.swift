import SwiftUI

/// Something a person flagged. Kept on this phone.
struct Report: Codable, Hashable, Identifiable {
    enum Reason: String, Codable, CaseIterable {
        case fake, consent, sexual, hate, minor
        var name: String {
            switch self {
            case .fake: "It's AI, or not a real photo";
            case .consent: "I didn't agree to this";
            case .sexual: "Nudity or sexual content";
            case .hate: "Bullying or hate";
            case .minor: "It shows someone under 18"
            }
        }
    }
    var id = UUID(); var date = Date(); var reason: Reason; var about: String; var ref: String
    /// Who it's about, what they wrote, and a copy of the photo until it has been sent.
    var whom: String?, words: String?, photo: UUID?, sent: Bool?
}

/// Report first, then decide about the person. The thing itself disappears straight away.
struct Reporting: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var on: Bool
    let friend: Friend?
    let about: String
    let ref: String
    var words: String?
    var remove: () -> Void
    @State private var after = false
    func body(content: Content) -> some View {
        content
            .confirmationDialog("What's wrong with it?", isPresented: $on, titleVisibility: .visible) {
                ForEach(Report.Reason.allCases, id: \.self) { r in
                    Button(r.name) {
                        store.file(Report(reason: r, about: about, ref: ref, whom: friend?.id, words: words)); after = true
                    }
                }
            } message: {
                Text("It disappears from your iPhone, and a person at Papped looks at it. \(about) isn't told.")
            }
            .alert("Reported", isPresented: $after) {
                if let friend {
                    Button("Block \(friend.name) too", role: .destructive) {
                        remove(); store.block(friend)
                    }
                }
                Button("Done") { remove() }
            } message: {
                Text(
                    friend == nil
                        ? "It's gone from this iPhone." : "Blocking also removes everything they've sent and stops them finding you.")
            }
    }
}

/// Plain answers, in the order people ask them.
struct RealScreen: View {
    @Environment(\.screen) private var screen
    private let rules: [(String, String)] = [
        ("One person, one account.", "You text us from your own number, so nobody can open a second account on it or use somebody else's."),
        (
            "A real face.",
            "The face check asks for movements in an order nobody can guess and looks for depth, so a photo or a screen won't pass."
        ),
        ("Nobody can borrow yours.", "The photo strangers see is taken live, during the check. Nobody can put somebody else's face there."),
        ("Your name needs your yes.", "If someone puts your name on a photo, nobody else sees it until you agree."),
        (
            "Numbers that mean something.",
            "\u{201C}Papped by\u{201D} counts different people who photographed someone, once each, and only when both agreed. There's nothing to buy."
        ),
        (
            "Taken in Papped.",
            "Photos from the camera in this app say so. Photos from your gallery are welcome too. They just don't get the mark."
        ),
        ("Found a fake?", "Report it from the menu on any post, comment or profile."),
    ]
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    Text("How we keep\nit real.").font(.fig(54)).tracking(-2.4).lineSpacing(-8).padding(.top, screen.top + 58)
                    ForEach(rules, id: \.0) { t, s in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t).font(.fig(28)).tracking(-0.6); Text(s).font(.fig(18, .regular)).foregroundStyle(Color.soft)
                        }.floatIn()
                    }
                    Text(
                        "Nobody can promise zero fakes. We make them slow, lonely and pointless."
                    ).font(.pen(31)).foregroundStyle(Color.pencil).floatIn()
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 70)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
    }
}
