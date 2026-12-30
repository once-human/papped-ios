import SwiftUI

/// Who is around, who your friends are, and who has got away so far.
struct PeopleScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @ObservedObject var nearby: Nearby
    @State private var adding = false
    @State private var text = ""
    @State private var wanted: Wanting?
    private struct Wanting: Identifiable { let id: String }
    var body: some View {
        let near = nearby.peers.filter { !store.isFriend($0.id) },
            names = store.lookouts + store.names.filter { !store.lookouts.contains($0) }
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("People").font(.fig(84)).tracking(-4.6).padding(.horizontal, 20)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Around you now").font(.fig(34)).tracking(-0.9)
                        if near.isEmpty {
                            Text("Ask a friend to open People on their phone, next to you. They'll show up here.").font(.fig(18)).padding(
                                .top, 8)
                        }
                        ForEach(near) { p in
                            HStack {
                                Text(p.name).font(.pen(46)).lineLimit(1).minimumScaleFactor(0.6); Spacer()
                                Button {
                                    nearby.add(p)
                                } label: {
                                    Text(nearby.asking.contains(p.id) ? Identity.code(p.id, store.identity.id) : "Add").font(.fig(17))
                                        .foregroundStyle(Color.paper)
                                        .padding(.horizontal, 22).frame(minHeight: 46).background(Color.ink, in: Capsule())
                                }.buttonStyle(.plain).disabled(nearby.asking.contains(p.id))
                            }.frame(height: 72).transition(.opacity)
                        }
                    }.padding(22).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(
                        .top, 14
                    ).animation(.settle, value: near).floatIn()
                    head("Friends", store.friends.isEmpty ? "Nobody yet. You add each other in person, so every one of them is real." : nil)
                    ForEach(store.friends) { f in
                        let wait = store.waitingFor(f.id).count, here = nearby.here.contains(f.id), with = store.carriers(for: f.id)
                        Button {
                            router.go(.friend(f.id))
                        } label: {
                            line(
                                f.name,
                                wait > 0
                                    ? (here ? "handing over" : with.first.map { "\($0) is carrying it" } ?? "\(wait) on the way")
                                    : here ? "next to you" : f.card == nil ? "add again" : "", "chevron.right")
                        }.buttonStyle(.plain).padding(.horizontal, 22)
                    }
                    ForEach(store.carrying, id: \.friend.id) { f, n in
                        Text("You're carrying \(n == 1 ? "something" : "\(n) things") for \(f.name). It's sealed, so no peeking.").font(
                            .pen(32)
                        ).foregroundStyle(
                            Color.pencil
                        ).padding(.horizontal, 22).padding(.top, 22)
                    }
                    if !ranked.isEmpty { most.padding(.top, 54) }
                    head("On the lookout", "Everyone you want to catch. Tap a name to send their poster, or go and get them.")
                    ForEach(names, id: \.self) { n in
                        let t = store.times(n)
                        Button {
                            wanted = Wanting(id: n)
                        } label: {
                            line(
                                n, t == 0 ? "still at large" : t == 1 ? "caught once" : "caught \(t) times", "chevron.right", struck: t > 0)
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
                        adding = true
                    } label: {
                        HStack {
                            Image(systemName: "plus"); Text("Add a name")
                        }.font(.fig(18)).frame(maxWidth: .infinity, minHeight: 58).overlay(Capsule().stroke(Color.ink, lineWidth: 1.5))
                            .contentShape(Capsule())
                    }.buttonStyle(.plain).padding(22)
                    Color.clear.frame(height: 40)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .sheet(item: $wanted) { w in
            WantedSheet(name: w.id) {
                store.look(w.id, true); router.open(.camera(nil))
            }.environment(\.screen, screen)
        }
        .task {
            if Camera.isTest, Camera.testScreen == "wanted" {
                try? await Task.sleep(for: .milliseconds(500)); wanted = Wanting(id: "Kabir")
            }
        }
        .alert("Who are you after?", isPresented: $adding) {
            TextField("Their name", text: $text);
            Button("Add") {
                let n = text.trimmed; text = "";
                if !n.isEmpty {
                    withAnimation(.settle) {
                        if !store.names.contains(n) { store.data.crew.append(n) }; store.look(n, true)
                    }
                }
            }; Button("Cancel", role: .cancel) { text = "" }
        }
    }
    private func head(_ t: String, _ sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.fig(34)).tracking(-0.9); if let sub { Text(sub).font(.fig(18, .regular)).foregroundStyle(Color.soft) }
        }.padding(.horizontal, 22).padding(.top, 48).padding(.bottom, 6).floatIn()
    }
    private func line(_ n: String, _ note: String, _ icon: String, struck: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(n).font(.pen(46)).lineLimit(1).overlay {
                    Rectangle().fill(Color.pencil).frame(height: 3).rotationEffect(.degrees(-3)).scaleEffect(x: struck ? 1.08 : 0)
                }; Spacer(); Text(note).font(.fig(16, .regular)).foregroundStyle(Color.soft);
                Image(systemName: icon).foregroundStyle(Color.soft)
            }.frame(height: 70)
            Rectangle().fill(Color.ink.opacity(0.35)).frame(height: 1)
        }.contentShape(Rectangle())
    }
    /// Real numbers only: yours, and the ones printed in your friends' latest articles.
    private var ranked: [(String, Int)] {
        let f = store.friends.compactMap { f in store.theirs.first { $0.ownerID == f.id }.map { (f.name, $0.pappedBy) } }
        return f.isEmpty ? [] : (f + [(store.data.name, store.pappedBy)]).sorted { $0.1 > $1.1 }
    }
    private var most: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Most papped").font(.fig(58)).tracking(-2.8)
            Text("Counted in people who caught them, not people who watched.").font(.fig(18)).padding(.top, 6).padding(.bottom, 18)
            ForEach(ranked, id: \.0) { n, c in
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(n).font(.pen(50)).lineLimit(1); Spacer(); Text("\(c)").font(.fig(62)).tracking(-3).monospacedDigit()
                    }.frame(height: 82); Rectangle().frame(height: 1.5)
                }.accessibilityElement(children: .combine).floatIn()
            }
        }.foregroundStyle(Color.card).padding(.horizontal, 22).padding(.vertical, 54).background(Tone.red.color)
    }
}

/// A friend's profile, built from what they have handed you.
struct FriendScreen: View {
    @Environment(Store.self) private var store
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
            let kept = store.feed.filter { $0.owner == id }.map { $0.pic.print() }
            let theirs = issues.flatMap(\.pics).filter { $0.by == f.name && $0.file != nil }.enumerated().map { $1.print($0) }
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ProfileCover(
                            title: f.name, photo: kept.first ?? shots.first ?? issues.first?.cover?.print(),
                            line: shots.isEmpty ? "Still\nat large." : "Caught,\nby you.",
                            sub: "Friends since \(f.since.formatted(.dateTime.day().month(.wide)))", papped: issues.first?.pappedBy,
                            caught: issues.first?.caught
                        )
                        .overlay(alignment: .bottom) {
                            Button {
                                store.look(f.name, true); router.open(.camera(nil))
                            } label: {
                                Text("Pap \(f.name)").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 54)
                                    .background(Color.card, in: Capsule())
                            }.buttonStyle(.plain).padding(.horizontal, 20).padding(.bottom, 112)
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
                                        ?? "They'll arrive when you, or a friend you share, next see them.")
                            ).font(
                                .fig(18)
                            ).padding(22).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(.top, 40)
                        }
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
            .modifier(Reporting(on: $reporting, friend: f, about: f.name, ref: f.id) {})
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
