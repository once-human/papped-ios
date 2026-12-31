import CoreImage.CIFilterBuiltins
import SwiftUI

/// What a link or a code carries: enough to find somebody, and to be sure it's them.
struct Invite: Identifiable, Hashable {
    var username: String?, name: String, card: Data
    var id: String { Identity.id(of: card) }
    static func link(_ store: Store) -> URL {
        var c = URLComponents(); c.scheme = "papped"; c.host = "add"
        c.queryItems =
            [
                .init(
                    name: "k",
                    value: Data(store.identity.card).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(
                        of: "/", with: "_")), .init(name: "n", value: store.data.name),
            ] + (store.data.username.map { [.init(name: "u", value: $0)] } ?? [])
        return c.url!
    }
    init?(_ u: URL) {
        guard u.scheme == "papped", u.host() == "add", let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems else {
            return nil
        }
        func v(_ k: String) -> String? { q.first { $0.name == k }?.value }
        guard
            let k = v("k").flatMap({
                Data(base64Encoded: $0.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"))
            }), Identity.signer(k) != nil, Identity.opener(k) != nil
        else { return nil }
        card = k; name = String((v("n") ?? "Someone").trimmed.prefix(40)); username = v("u").map { SignUp.clean($0) }
    }
}

/// Before you're friends you see three things: a name, their letter or the picture they chose to show, and how many people have papped them.
struct PersonCard: View {
    @Environment(Online.self) private var online
    let person: Online.Person
    @State private var face: UIImage?
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            ZStack {
                Stock(.envelope)
                if let face { Image(uiImage: face).resizable().scaledToFill() } else { Text(person.name.prefix(1)).font(.pen(80)) }
            }
            .frame(width: 112, height: 140).clipped().padding([.horizontal, .top], 7).padding(.bottom, 22).background {
                Stock(.card).shadow(color: .ink.opacity(0.28), radius: 8, y: 5)
            }.rotationEffect(.degrees(-2))
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.fig(36)).tracking(-1.3).lineLimit(2).minimumScaleFactor(0.6)
                if let u = person.username { Text("@\(u)").font(.fig(17, .regular)).foregroundStyle(Color.soft) }
                Text("Papped by \(person.papped) \(person.papped == 1 ? "person" : "people")").font(.pen(30)).foregroundStyle(Color.pencil)
                    .padding(.top, 8)
            }.padding(.top, 8)
            Spacer(minLength: 0)
        }.foregroundStyle(Color.ink).task(id: person.id) {
            let f = await online.face(person); withAnimation(.easeInOut) { face = f }
        }
    }
}

struct AddFriendSheet: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(\.dismiss) private var dismiss
    var invite: Invite?
    @State private var text = ""
    @State private var own = ""
    @State private var found: Online.Person?
    @State private var trouble: String?
    @State private var busy = false
    @FocusState private var focus: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let invite, found == nil { offline(invite) } else { search }
                if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil) }
                if let p = found { person(p) }
                if invite == nil, found == nil { mine }
            }.foregroundStyle(Color.ink).padding(24).padding(.top, 14)
        }.onPaper().presentationDragIndicator(.visible)
            .task { if let invite, online.exists, let u = invite.username { await look(u) } }
    }
    @ViewBuilder private var search: some View {
        Text("Add a friend").font(.fig(46)).tracking(-1.9)
        if online.exists, invite == nil {
            HStack(spacing: 10) {
                TextField("Their username", text: $text).font(.fig(20)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.asciiCapable).submitLabel(.search).focused($focus)
                    .onChange(of: text) { _, v in
                        let c = SignUp.clean(v); if c != v { text = c }; found = nil; trouble = nil
                    }.onSubmit { Task { await look(text) } }
                if busy {
                    ProgressView()
                } else {
                    Button("Find") { Task { await look(text) } }.font(.fig(17)).foregroundStyle(Color.pencil).disabled(text.count < 3)
                }
            }.padding(.horizontal, 18).frame(minHeight: 56).background(Color.card, in: Capsule()).overlay(
                Capsule().stroke(Color.ink.opacity(0.3), lineWidth: 1))
        }
    }
    @ViewBuilder private func person(_ p: Online.Person) -> some View {
        PersonCard(person: p)
        if p.id == store.identity.id {
            Text("That’s you.").font(.pen(36))
        } else if store.isFriend(p.id) {
            Text("You’re already friends.").font(.pen(36))
        } else if store.isBlocked(p.id) {
            Text("You blocked them. You can undo that in Settings.").font(.fig(17))
        } else if store.isPending(p.id), !online.asks.contains(where: { $0.id == p.id }) {
            Text("Asked. You’ll see their photos when they say yes.").font(.pen(34))
        } else {
            Button(online.asks.contains { $0.id == p.id } ? "Say yes" : "Ask to be friends") { act { try await online.ask(p) } }
                .buttonStyle(InkButton()).disabled(busy)
        }
    }
    @ViewBuilder private func offline(_ i: Invite) -> some View {
        Text(i.name).font(.fig(58)).tracking(-2.6).lineLimit(2).minimumScaleFactor(0.5)
        if i.id == store.identity.id {
            Text("That’s your own link.").font(.pen(36))
        } else if store.isFriend(i.id) {
            Text("You’re already friends.").font(.pen(36))
        } else if store.isPending(i.id) {
            Text("Nearly. Put your phones near each other with Papped open, and \(i.name) can say yes.").font(.fig(19))
        } else if busy {
            ProgressView()
        } else {
            Text("shared their link with you.").font(.fig(20))
            Button("Add \(i.name)") {
                withAnimation {
                    store.data.pending = (store.data.pending ?? []) + [Pending(id: i.id, card: i.card, name: i.name, username: i.username)]
                }
            }.buttonStyle(InkButton())
        }
    }
    @ViewBuilder private var mine: some View {
        if store.data.name == "You" || store.data.name.isEmpty { unnamed } else { card }
    }
    /// Looking around without a name yet. A link from nobody is no use to anybody.
    private var unnamed: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("First, what do your friends call you?").font(.fig(24)).tracking(-0.5)
            TextField("Your name", text: $own).font(.pen(44)).textContentType(.givenName).submitLabel(.done).onSubmit(name)
            Divider().overlay(Color.ink)
            Button("That’s me", action: name).buttonStyle(InkButton()).disabled(own.trimmed.count < 2)
        }.padding(.top, 8)
    }
    private func name() {
        guard own.trimmed.count >= 2 else { return }; Feel.play(.done); withAnimation(.settle) { store.rename(own.trimmed) }
    }
    @ViewBuilder private var card: some View {
        let u = Invite.link(store)
        VStack(spacing: 14) {
            if let c = Self.code(u) {
                Image(uiImage: c).interpolation(.none).resizable().frame(width: 214, height: 214).padding(20).background { Stock(.card) }
                    .compositingGroup().shadow(color: .ink.opacity(0.25), radius: 10, y: 6).rotationEffect(.degrees(-1.2))
                    .accessibilityLabel("Your code")
            }
            Text(store.data.username.map { "@\($0)" } ?? store.data.name).font(.pen(42))
            Text("A friend can point their iPhone’s camera at this.").font(.fig(17, .regular)).foregroundStyle(Color.soft)
                .multilineTextAlignment(.center)
            ShareLink(item: u, message: Text(store.data.username.map { "Add me on Papped. I’m @\($0)." } ?? "Add me on Papped.")) {
                Text("Send my link")
            }.buttonStyle(InkButton())
        }.frame(maxWidth: .infinity).padding(.top, 8)
    }
    static func code(_ u: URL) -> UIImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(u.absoluteString.utf8); f.correctionLevel = "L"
        let c = CIFilter.falseColor(); c.inputImage = f.outputImage; c.color0 = CIColor(red: 0.098, green: 0.09, blue: 0.086);
        c.color1 = CIColor(red: 0.984, green: 0.976, blue: 0.953)
        return c.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }.map { UIImage(cgImage: $0) }
    }
    private func look(_ u: String) async {
        busy = true; trouble = nil; defer { busy = false }
        do {
            let p = try await online.find(u)
            // A link carries their key, so even we can't swap somebody else in.
            if let invite, invite.id != p.id { trouble = "This link is old. Ask them for a new one."; return }
            withAnimation(.settle) { found = p }; focus = false
        } catch { trouble = Trouble.words(error) }
    }
    private func act(_ f: @escaping () async throws -> Void) {
        busy = true;
        Task { @MainActor in
            do { try await f() } catch { trouble = Trouble.words(error) }; busy = false
        }
    }
}
