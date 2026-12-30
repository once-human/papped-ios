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
}

/// Report first, then decide about the person. The thing itself disappears straight away.
struct Reporting: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var on: Bool
    let friend: Friend?
    let about: String
    let ref: String
    var remove: () -> Void
    @State private var after = false
    func body(content: Content) -> some View {
        content
            .confirmationDialog("What's wrong with it?", isPresented: $on, titleVisibility: .visible) {
                ForEach(Report.Reason.allCases, id: \.self) { r in
                    Button(r.name) {
                        store.file(Report(reason: r, about: about, ref: ref)); after = true
                    }
                }
            } message: {
                Text("It disappears from your iPhone. \(about) isn't told.")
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
    private let rules = [
        ("No uploads.", "Every photo is taken with the camera in this app. There is no button for anything else."),
        ("Met in person.", "You add friends while you're next to each other, so an account with nobody around it stays alone."),
        (
            "Nobody can be you.",
            "Your phone holds a secret key that never leaves it. Your friends' phones check it every time, so a copycat gets nowhere."
        ),
        ("One person counts once.", "The same friend catching you fifty times is still one. Buying numbers buys nothing."),
        ("You decide.", "Photos of you wait in your darkroom. Nothing goes on your profile until you print it."),
        ("Found a fake?", "Report it from the menu on any photo or article you've been sent."),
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
                        "Nobody can promise zero fakes. Someone could still point a camera at a screen. We make it slow, lonely and pointless."
                    ).font(.pen(31)).foregroundStyle(Color.pencil).floatIn()
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 70)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
    }
}
