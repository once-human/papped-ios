import SwiftUI

extension Router {
    /// Somebody's profile, from wherever their face or name is. Yours is the last tab.
    func who(_ id: String, _ name: String, _ store: Store) {
        if id == store.identity.id || (id.isEmpty && name == store.data.name) { home(.you); return }
        if let f = store.friends.first(where: { $0.id == id }) ?? (id.isEmpty ? store.friend(named: name) : nil) {
            if here != .friend(f.id) { go(.friend(f.id)) }
        } else if !name.isEmpty {
            go(.person(name))
        }
    }
}
/// A face or a name that opens that person's profile.
struct WhoButton<L: View>: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var id = ""
    let name: String
    @ViewBuilder var label: L
    var body: some View {
        Button {
            router.who(id, name, store)
        } label: {
            label.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(id == store.identity.id ? "Your profile" : "\(name)'s profile")
    }
}

/// Everyone you know, with a way to find one. Used wherever you have to choose somebody.
struct FriendList<R: View>: View {
    @Environment(Store.self) private var store
    let title: String
    var note: String?
    var skip: Set<String> = []
    @ViewBuilder var row: (Friend) -> R
    @State private var find = ""
    var body: some View {
        let all = store.closest.filter { !skip.contains($0.id) && $0.reachable && $0.fits(find) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text(title).font(.fig(40)).tracking(-1.6).padding(.top, 30)
                if let note { Text(note).font(.fig(17, .regular)).foregroundStyle(Color.soft).padding(.top, -8) }
                if store.friends.count > 6 { FindBox(text: $find) }
                ForEach(all) { row($0) }
                if all.isEmpty {
                    Text(find.isEmpty ? "Nobody to show yet." : "Nobody called that.").font(.pen(32)).foregroundStyle(Color.soft)
                }
            }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.bottom, 30)
        }.scrollDismissesKeyboard(.interactively).background(Color.paper.ignoresSafeArea()).presentationDetents([.medium, .large])
    }
}
extension Friend {
    func fits(_ t: String) -> Bool {
        let t = t.trimmed;
        return t.isEmpty || name.localizedCaseInsensitiveContains(t) || username?.localizedCaseInsensitiveContains(t) == true
    }
}
struct FindBox: View {
    @Binding var text: String
    var prompt = "Find somebody"
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.soft)
            TextField(prompt, text: $text).font(.fig(17)).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.soft).frame(width: 34, height: 44)
                }.buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }.padding(.leading, 16).padding(.trailing, text.isEmpty ? 16 : 4).frame(height: 46).background(
            Color.ink.opacity(0.07), in: Capsule())
    }
}
/// Send something to one friend after another.
struct SendSheet: View {
    @Environment(Store.self) private var store
    var title = "Send it to"
    var skip: Set<String> = []
    var send: (Friend) -> Void
    @State private var sent: Set<String> = []
    var body: some View {
        FriendList(title: title, skip: skip) { f in
            HStack(spacing: 14) {
                FaceStamp(friend: f, size: 48); Text(f.name).font(.fig(20)).lineLimit(1); Spacer()
                Button(sent.contains(f.id) ? "Sent" : "Send") {
                    send(f); withAnimation { _ = sent.insert(f.id) }
                }.font(.fig(16)).buttonStyle(.glassProminent).tint(.flashRed).disabled(sent.contains(f.id))
            }
        }.sensoryFeedback(.success, trigger: sent)
    }
}
/// Who's in a photo, after it was posted. On yours you put names on it. On somebody else's you tell the person, and they decide.
struct TagSheet: View {
    @Environment(Store.self) private var store
    let pap: Pap
    @State private var told: Set<String> = []
    var body: some View {
        let mine = store.isMine(pap), now = store.pap(pap.id) ?? pap
        VStack(spacing: 0) {
            FriendList(
                title: "Who's in this?",
                note: mine
                    ? "They're asked first. Nobody sees their name until they say yes."
                    : "Only they'll be told. If it's them, they can add their name.", skip: [pap.owner]
            ) { f in
                let on = now.tags?.first { $0.id == f.id }
                HStack(spacing: 14) {
                    FaceStamp(friend: f, size: 48)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(f.name).font(.fig(20)).lineLimit(1)
                        if let on { Text(on.ok ? "In it" : "Asked").font(.fig(15, .regular)).foregroundStyle(Color.soft) }
                    }
                    Spacer()
                    if mine, let on {
                        Button("Take off") { withAnimation { store.unname(on, on: now) } }.font(.fig(16)).buttonStyle(.glass)
                    } else if on?.ok != true {
                        Button(told.contains(f.id) ? "Told" : mine ? "Add" : "Tell them") {
                            if mine { store.addName(f, on: now) } else { store.nudge(f, now) }; withAnimation { _ = told.insert(f.id) }
                        }.font(.fig(16)).buttonStyle(.glassProminent).tint(.flashRed).disabled(told.contains(f.id))
                    }
                }
            }
            if !mine, !store.isNamed(now), now.posted, now.asset == nil {
                Button("It's me, add my name") { withAnimation { store.claim(now) } }.buttonStyle(InkButton()).padding(.horizontal, 22)
                    .padding(.vertical, 12)
            }
        }.background(Color.paper.ignoresSafeArea()).sensoryFeedback(.success, trigger: told)
    }
}
