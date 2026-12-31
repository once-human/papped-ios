import SwiftUI

/// Your friends, what they last said, and anyone asking to be one.
struct FriendsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @ObservedObject var nearby: Nearby
    @State private var naming = false
    @State private var text = ""
    @State private var wanted: Wanting?
    @State private var trouble: String?
    /// Chats, everyone, or the ones you want to catch.
    @State private var part = 0
    @State private var find = ""
    private struct Wanting: Identifiable { let id: String }
    /// The ones you kept at the top, then whoever spoke last. When you're looking for somebody it's everyone.
    private var talking: [Friend] {
        let pins = store.data.pins ?? []
        return store.friends.filter {
            $0.fits(find) && (!find.trimmed.isEmpty || pins.contains($0.id) || !store.chat($0.id).isEmpty || store.friends.count < 12)
        }
        .sorted {
            let a = pins.contains($0.id), b = pins.contains($1.id); if a != b { return a }
            return (store.chat($0.id).last?.date ?? $0.since) > (store.chat($1.id).last?.date ?? $1.since)
        }
    }
    var body: some View {
        Page {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("Friends").font(.fig(84)).tracking(-4.6).padding(.horizontal, 20)
                    requests
                    if store.friends.isEmpty {
                        empty; near; lookout
                    } else {
                        VStack(spacing: 12) {
                            FindBox(text: $find)
                            Picking(options: ["Chats", "Everyone \(store.friends.count)", "Lookout"], on: $part)
                        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8)
                        // Rebuilt for each part. Otherwise a row from one list stays put in the next.
                        LazyVStack(alignment: .leading, spacing: 0) {
                            switch part {
                            case 0:
                                near; list
                                ForEach(find.isEmpty ? store.carrying : [], id: \.friend.id) { f, n in
                                    Text(
                                        "You're carrying \(n == 1 ? "something" : "\(n) things") for \(f.name). It's sealed, so no peeking."
                                    )
                                    .font(
                                        .pen(32)
                                    ).foregroundStyle(Color.pencil).padding(.horizontal, 22).padding(.top, 22)
                                }
                            case 1: near; everyone
                            default: lookout
                            }
                        }.id(part)
                    }
                    Color.clear.frame(height: 40)
                }.foregroundStyle(Color.ink)
            }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.adder = .init()
                } label: {
                    Image(systemName: "person.badge.plus")
                }.accessibilityLabel("Add a friend")
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .sheet(item: $wanted) { w in
            WantedSheet(name: w.id) {
                store.look(w.id, true); router.open(.camera(nil))
            }.environment(\.screen, screen)
        }
        .task {
            if Camera.isTest, Camera.testScreen == "everyone" { part = 1 }
            if Camera.isTest, Camera.testScreen == "wanted" {
                try? await Task.sleep(for: .milliseconds(500)); wanted = Wanting(id: "Kabir")
            }
        }
        .alert("Who are you after?", isPresented: $naming) {
            TextField("Their name", text: $text)
            Button("Add") {
                let n = text.trimmed; text = ""; guard !n.isEmpty else { return }
                withAnimation(.settle) {
                    if !store.names.contains(n) { store.data.crew.append(n) }; store.look(n, true)
                }
            }
            Button("Cancel", role: .cancel) { text = "" }
        }
        .alert(trouble ?? "", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} }
    }
    @ViewBuilder private var requests: some View {
        ForEach(online.asks) { p in
            VStack(alignment: .leading, spacing: 18) {
                PersonCard(person: p)
                HStack(spacing: 10) {
                    Button("Add them") { Task { do { try await online.accept(p) } catch { trouble = Trouble.words(error) } } }.buttonStyle(
                        InkButton())
                    Button("Not now") { Task { await online.decline(p) } }.font(.fig(18)).frame(maxWidth: .infinity, minHeight: 58).overlay(
                        Capsule().stroke(Color.ink, lineWidth: 1.5))
                }.buttonStyle(.plain)
            }.padding(22).background(Color.envelope).padding(.top, 14).transition(.opacity)
        }
    }
    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("It's quiet\nin here.").font(.fig(50)).tracking(-2).lineSpacing(-7)
            Text("Papped is only as good as your friends. Send three of them your link and it starts tonight.").font(.fig(19, .regular))
                .foregroundStyle(Color.soft)
            ShareLink(
                item: Invite.link(store), message: Text(store.data.username.map { "Add me on Papped. I'm @\($0)." } ?? "Add me on Papped.")
            ) { Text("Send my link") }.buttonStyle(InkButton()).padding(.top, 6)
        }.padding(.horizontal, 22).padding(.top, 30).floatIn()
    }
    @ViewBuilder private var list: some View {
        ForEach(talking) { row($0) }
        if talking.isEmpty { Text("Nobody called that.").font(.pen(34)).foregroundStyle(Color.soft).padding(22) }
    }
    /// The face goes to their profile. The rest goes to your chat.
    private func row(_ f: Friend) -> some View {
        let m = store.chat(f.id).last, new = store.unread(f.id), pin = store.data.pins?.contains(f.id) == true
        return HStack(spacing: 14) {
            WhoButton(id: f.id, name: f.name) { FaceStamp(friend: f, size: 64) }
            Button {
                router.go(.chat(f.id))
            } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(f.name).font(.fig(23)).tracking(-0.5).lineLimit(1)
                            if pin { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Color.soft) }
                        }
                        Text(m.map { ($0.mine && !$0.text.isEmpty ? "You: " : "") + $0.short } ?? status(f)).font(
                            .fig(16, new > 0 ? .medium : .regular)
                        )
                        .foregroundStyle(new > 0 ? Color.ink : Color.soft).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if new > 0 {
                        Text("\(new)").font(.fig(15)).monospacedDigit().foregroundStyle(Color.card).frame(minWidth: 26, minHeight: 26)
                            .background(Color.flashRed, in: Circle())
                    } else if let h = store.isHere(f.id) {
                        Text(h.typing ? "typing…" : "in your chat").font(.pen(27)).foregroundStyle(Color.pencil)
                    } else if nearby.here.contains(f.id) {
                        Text("here").font(.pen(27)).foregroundStyle(Color.pencil)
                    } else if let m {
                        Text(m.date.brief).font(.fig(14, .regular)).foregroundStyle(Color.soft)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.padding(.horizontal, 22).padding(.vertical, 11).contentShape(Rectangle()).contextMenu {
            Button(pin ? "Unpin" : "Keep at the top", systemImage: pin ? "pin.slash" : "pin") {
                withAnimation(.settle) { store.data.pins = (store.data.pins ?? []).filter { $0 != f.id } + (pin ? [] : [f.id]) }
            }
            Button("See profile", systemImage: "person.crop.square") { router.go(.friend(f.id)) }
            Button("Pap \(f.name)", systemImage: "camera") {
                store.look(f.name, true); router.open(.camera(nil))
            }
        }
    }
    /// All of them by name, with letters to find your way when there are a lot.
    @ViewBuilder private var everyone: some View {
        let all = store.friends.filter { $0.fits(find) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let groups = Dictionary(grouping: all) { $0.name.prefix(1).uppercased() }.sorted { $0.key < $1.key }, many = all.count > 15
        ForEach(groups, id: \.key) { k, people in
            if many { Text(k).font(.fig(22)).foregroundStyle(Color.flashRed).padding(.horizontal, 22).padding(.top, 14) }
            ForEach(people) { f in
                Button {
                    router.go(.friend(f.id))
                } label: {
                    HStack(spacing: 14) {
                        FaceStamp(friend: f, size: 52)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(f.name).font(.fig(20)).lineLimit(1)
                            Text(f.username.map { "@\($0)" } ?? "friends since \(f.since.formatted(.dateTime.month(.wide).year()))").font(
                                .fig(15, .regular)
                            )
                            .foregroundStyle(Color.soft).lineLimit(1)
                        }
                        Spacer(); Image(systemName: "chevron.right").foregroundStyle(Color.soft)
                    }.padding(.horizontal, 22).padding(.vertical, 8).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        if all.isEmpty { Text("Nobody called that.").font(.pen(34)).foregroundStyle(Color.soft).padding(22) }
    }
    private func status(_ f: Friend) -> String {
        !f.reachable ? "Add each other again to connect" : store.chat(f.id).isEmpty ? "Say something" : ""
    }
    /// Works with no internet at all, so it's always here.
    @ViewBuilder private var near: some View {
        let p = nearby.peers.filter { !store.isFriend($0.id) }
        if !p.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Near you now").font(.fig(34)).tracking(-0.9)
                ForEach(p) { p in
                    HStack {
                        FaceStamp(.name(p.name), size: 44); Text(p.name).font(.pen(46)).lineLimit(1).minimumScaleFactor(0.6); Spacer()
                        Button {
                            nearby.add(p)
                        } label: {
                            Text(nearby.asking.contains(p.id) ? "Asked" : "Add").font(.fig(17)).foregroundStyle(Color.paper).padding(
                                .horizontal, 22
                            ).frame(minHeight: 46).background(Color.ink, in: Capsule())
                        }.buttonStyle(.plain).disabled(nearby.asking.contains(p.id))
                    }.frame(height: 72)
                }
            }.padding(22).padding(.vertical, 8).background(Color.envelope).padding(.top, 34).transition(.opacity)
        }
        ForEach(store.data.pending ?? []) { p in
            HStack {
                FaceStamp(.name(p.name), size: 38); Text(p.name).font(.fig(20)); Spacer();
                Text("asked").font(.pen(28)).foregroundStyle(Color.soft)
            }.padding(.horizontal, 22).frame(minHeight: 54)
                .contextMenu {
                    Button("Take it back", role: .destructive) { withAnimation { store.data.pending?.removeAll { $0.id == p.id } } }
                }
        }
    }
    private var lookout: some View {
        let names = (store.lookouts + store.names.filter { !store.lookouts.contains($0) }).filter {
            find.trimmed.isEmpty || $0.localizedCaseInsensitiveContains(find.trimmed)
        }
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("On the lookout").font(.fig(34)).tracking(-0.9)
                Text("Everyone you want to catch. Tap a name to send their poster.").font(.fig(18, .regular)).foregroundStyle(Color.soft)
            }.padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 6)
            ForEach(names, id: \.self) { n in
                let t = store.times(n)
                Button {
                    wanted = Wanting(id: n)
                } label: {
                    line(n, t == 0 ? "still at large" : t == 1 ? "caught once" : "caught \(t) times", struck: t > 0)
                }.buttonStyle(.plain).padding(.horizontal, 22)
                    .contextMenu {
                        if store.data.crew.contains(n) {
                            Button("Take off the list", role: .destructive) {
                                withAnimation(.settle) {
                                    store.data.crew.removeAll { $0 == n }; store.look(n, false)
                                }
                            }
                        }
                    }
            }
            Button {
                naming = true
            } label: {
                HStack {
                    Image(systemName: "plus"); Text("Add a name")
                }.font(.fig(18)).frame(maxWidth: .infinity, minHeight: 58).overlay(Capsule().stroke(Color.ink, lineWidth: 1.5))
                    .contentShape(Capsule())
            }.buttonStyle(.plain).padding(22)
        }
    }
    private func line(_ n: String, _ note: String, struck: Bool) -> some View {
        VStack(spacing: 0) {
            HStack {
                FaceStamp(store.friend(named: n).map(FaceStamp.Who.friend) ?? .name(n), size: 42).padding(.trailing, 6)
                Text(n).font(.pen(46)).lineLimit(1).overlay {
                    Rectangle().fill(Color.pencil).frame(height: 3).rotationEffect(.degrees(-3)).scaleEffect(x: struck ? 1.08 : 0)
                }
                Spacer(); Text(note).font(.fig(16, .regular)).foregroundStyle(Color.soft);
                Image(systemName: "chevron.right").foregroundStyle(Color.soft)
            }.frame(height: 70)
            Rectangle().fill(Color.ink.opacity(0.35)).frame(height: 1)
        }.contentShape(Rectangle())
    }
}

/// A friend's profile, built from what they have handed you.
struct FriendScreen: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: String
    @ObservedObject var nearby: Nearby
    @State private var removing = false
    @State private var reporting = false
    @State private var blocking = false
    var body: some View {
        if let f = store.friends.first(where: { $0.id == id }) {
            let issues = store.theirs.filter { $0.ownerID == id }, shots = store.shots(of: f.name).map(store.print),
                wait = store.waitingFor(id).count
            let paps = store.feed.filter { $0.owner == id }, posts = paps.filter(\.posted),
                kept = paps.filter { !$0.posted }.map { $0.pic.print() }
            let theirs = issues.flatMap(\.pics).filter { $0.by == f.name && $0.file != nil }.enumerated().map { $1.print($0) }
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ProfileCover(
                            title: f.name,
                            photo: f.cover.map { Print(id: $0.uuidString, file: $0) } ?? kept.first ?? posts.first?.pic.print() ?? shots
                                .first ?? issues.first?.cover?.print(),
                            line: shots.isEmpty ? "Still\nat large." : "Caught,\nby you.",
                            sub: (f.username.map { "@\($0), " } ?? "")
                                + (f.isExample ? "an example" : "friends since \(f.since.formatted(.dateTime.day().month(.wide)))"),
                            live: f.portrait, faced: f.faced,
                            face: .friend(f),
                            papped: f.papped ?? issues.first?.pappedBy,
                            caught: f.caught ?? issues.first?.caught
                        )
                        .overlay(alignment: .bottom) {
                            Button {
                                store.look(f.name, true); router.open(.camera(nil))
                            } label: {
                                Text("Pap \(f.name)").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 54)
                                    .background(Color.card, in: Capsule())
                            }.buttonStyle(.plain).padding(.leading, 20).padding(.trailing, 132).padding(.bottom, 112)
                        }
                        .overlay(alignment: .bottomTrailing) {
                            Button {
                                router.go(.chat(id))
                            } label: {
                                Text("Chat").font(.fig(18)).foregroundStyle(Color.card).frame(width: 102, height: 54).background(
                                    Color.flashRed, in: Capsule())
                            }.buttonStyle(.plain).padding(.trailing, 20).padding(.bottom, 112)
                        }
                        if let i = issues.first {
                            Text("\(f.name)'s articles").font(.fig(32)).tracking(-0.7).padding(.top, 46).padding(.horizontal, 22).padding(
                                .bottom, 18)
                            Shelf(issues: issues)
                        } else {
                            Color.clear.frame(height: 20)
                        }
                        if wait > 0 {
                            Text(
                                (wait == 1 ? "One thing on its way" : "\(wait) things on their way") + " to \(f.name). "
                                    + (store.carriers(for: id).first.map { "\($0) is carrying it, sealed." }
                                        ?? (online.isOn
                                            ? "They'll arrive when \(f.name) opens Papped."
                                            : "They'll arrive when you, or a friend you share, next see them."))
                            ).font(
                                .fig(18)
                            ).padding(22).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(.top, 40)
                        }
                        Together(friend: f)
                        if !posts.isEmpty { PostGrid(posts: posts).padding(.top, 50) }
                        Prints(caught: kept + shots, shot: theirs, none: ("You haven't caught them yet.", "Nothing by them yet.")).padding(
                            .top, 50)
                        Color.clear.frame(height: 80)
                    }.foregroundStyle(Color.ink)
                }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
            } glass: {
                EmptyView()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report", systemImage: "flag") { reporting = true };
                        Button("Block", systemImage: "hand.raised", role: .destructive) { blocking = true };
                        Button("Remove friend", systemImage: "person.badge.minus", role: .destructive) { removing = true }
                    } label: {
                        Image(systemName: "ellipsis")
                    }.accessibilityLabel("More")
                }
            }
            .modifier(Reporting(on: $reporting, friend: f, about: f.name, ref: f.id, words: "the account") {})
            .confirmationDialog(
                "Block \(f.name)? Everything they sent goes, and they can't find you.", isPresented: $blocking, titleVisibility: .visible
            ) {
                Button("Block", role: .destructive) {
                    router.back(); withAnimation(.settle) { store.block(f) }
                }
            }
            .confirmationDialog("Remove \(f.name)? Their photos and articles go too.", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    router.back(); withAnimation(.settle) { store.unfriend(f) }
                }
            }
        }
    }
}

extension Date {
    /// The shortest way to say when, for lists: 9:41 PM, Tue, 3 Dec.
    var brief: String {
        Calendar.current.isDateInToday(self)
            ? formatted(date: .omitted, time: .shortened)
            : self > .now.addingTimeInterval(-6 * 86400)
                ? formatted(.dateTime.weekday(.abbreviated)) : formatted(.dateTime.day().month(.abbreviated))
    }
}
