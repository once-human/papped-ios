import SwiftUI

/// Who is around, who your friends are, and who has got away so far.
struct PeopleScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @Environment(Server.self) private var server
    @ObservedObject var nearby: Nearby
    @State private var mine: String?
    @State private var typing = false
    @State private var code = ""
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
                                    Text(nearby.asking.contains(p.id) ? "Asked" : "Add").font(.fig(17)).foregroundStyle(Color.paper)
                                        .padding(.horizontal, 22).frame(minHeight: 46).background(Color.ink, in: Capsule())
                                }.buttonStyle(.plain).disabled(nearby.asking.contains(p.id))
                            }.frame(height: 72).transition(.opacity)
                        }
                    }.padding(22).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(
                        .top, 14
                    ).animation(.settle, value: near).floatIn()
                    if server.signedIn { away }
                    head("Friends", store.friends.isEmpty ? "Nobody yet. You both have to say yes, so every one of them is real." : nil)
                    ForEach(store.friends) { f in
                        let wait = store.waitingFor(f.id).count, here = nearby.peers.contains { $0.id == f.id },
                            last = store.theirs.first { $0.ownerID == f.id }
                        Button {
                            router.go(.friend(f.id))
                        } label: {
                            line(
                                f.name,
                                wait > 0
                                    ? (here ? "handing over" : "\(wait) to hand over")
                                    : here ? "next to you" : last.map { "issue \($0.number) is out" } ?? "", "chevron.right")
                        }.buttonStyle(.plain).padding(.horizontal, 22)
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
    /// For friends in another city: a code that works once.
    private var away: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(mine == nil ? "Not in the same room?" : "Read them this").font(.fig(34)).tracking(-0.9)
            if let mine {
                Text(mine).font(.fig(62, .semibold)).tracking(4).minimumScaleFactor(0.6).lineLimit(1).padding(.top, 4).textSelection(
                    .enabled
                )
                .accessibilityLabel(mine.map(String.init).joined(separator: " ")).transition(.opacity)
            }
            Text(mine == nil ? "Read a friend your code, or type in theirs." : "It works once, for ten minutes.").font(.fig(18)).padding(
                .top, 6)
            HStack(spacing: 10) {
                choice(mine == nil ? "Get a code" : "New code") {
                    Task {
                        do { let c = try await server.invite(); withAnimation(.settle) { mine = c } } catch {
                            server.trouble = error.localizedDescription
                        }
                    }
                }
                choice("Type theirs") { typing = true }
            }.padding(.top, 18)
        }.foregroundStyle(Color.card).padding(22).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).background(
            Ink.blue.color
        )
        .alert("Their code", isPresented: $typing) {
            TextField("Six letters", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("Add") {
                let c = code; code = ""
                Task {
                    do {
                        let f = try await server.join(c); withAnimation(.settle) { store.befriend(f.id, f.name) }; await server.sync(store)
                    } catch {
                        server.trouble = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) { code = "" }
        }
    }
    private func choice(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.fig(17)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 48).background(
                Color.card, in: Capsule())
        }.buttonStyle(.plain)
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
    /// Real numbers only: yours, and the ones printed in your friends' latest issues.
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
            let theirs = issues.flatMap(\.pics).filter { $0.by == f.name && $0.file != nil }.enumerated().map { $1.print($0) }
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ProfileCover(
                            title: f.name, photo: shots.first ?? issues.first?.cover?.print(),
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
                            Text("\(f.name)'s magazine").font(.fig(32)).tracking(-0.7).padding(.top, 46).padding(.horizontal, 22).padding(
                                .bottom, 18)
                            Shelf(issues: issues)
                        } else {
                            Text("\(f.name)'s magazine turns up here after you've been together.").font(.fig(20)).padding(22).padding(
                                .top, 20)
                        }
                        if wait > 0 {
                            Text(wait == 1 ? "One thing to hand over when you meet." : "\(wait) things to hand over when you meet.").font(
                                .fig(18)
                            ).padding(22).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(.top, 40)
                        }
                        Prints(caught: shots, shot: theirs, none: ("You haven't caught them yet.", "Nothing by them yet.")).padding(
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
            .confirmationDialog("Remove \(f.name)? Their issues go too.", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    router.back(); withAnimation(.settle) { store.unfriend(f) }
                }
            }
        }
    }
}
