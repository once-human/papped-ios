import SwiftUI

/// One post, on its own, with everything said about it.
struct PapScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let first: Pap
    init(pap: Pap) { first = pap }
    @State private var text = ""
    @State private var page: Int?
    @State private var reporting = false
    @State private var removing = false
    @State private var editing = false
    @State private var words = ""
    @State private var speaking = Speaking()
    @State private var tagging = false
    @State private var sending = false
    @State private var reported: Remark?
    @State private var flagging = false
    @FocusState private var typing: Bool
    /// The latest version, because names and words can change while you're looking.
    private var pap: Pap { store.pap(first.id) ?? first }
    private var mine: Bool { store.isMine(pap) }
    private var friend: Friend? { store.friends.first { $0.id == pap.owner } }
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    photos.padding(.top, screen.top + 54)
                    heading
                    if let t = pap.text, !t.isEmpty {
                        Text(t).font(.fig(20, .regular)).textSelection(.enabled).padding(.horizontal, 20).padding(.top, 10)
                    }
                    named.padding(.horizontal, 20).padding(.top, 10)
                    pleas
                    Comments(pap: pap, speaking: $speaking) {
                        text = speaking.edit?.text ?? ""; typing = true
                    } report: {
                        reported = $0; flagging = true
                    }
                    Color.clear.frame(height: 24)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).defaultScrollAnchor(Camera.isTest && Camera.testScreen == "said" ? .bottom : .top)
                .scrollDismissesKeyboard(.interactively).ignoresSafeArea(edges: .top).onPaper()
        } glass: {
            EmptyView()
        }
        .safeAreaBar(edge: .bottom) {
            box.background {
                LinearGradient(
                    stops: [.init(color: .paper.opacity(0), location: 0), .init(color: .paper, location: 0.35)], startPoint: .top,
                    endPoint: .bottom
                )
                .padding(.top, -22).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .onAppear { store.sawPap(first.id) }
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if pap.asset == nil { ToolbarItem(placement: .topBarTrailing) { menu } }
        }
        .confirmationDialog(
            mine ? "Delete this? It goes from your friends’ phones too." : "Hide this post? \(pap.who) isn’t told.", isPresented: $removing,
            titleVisibility: .visible
        ) {
            Button(mine ? "Delete it" : "Hide it", role: .destructive) { gone() }
        }
        .sheet(isPresented: $tagging) { TagSheet(pap: pap) }.sheet(isPresented: $sending) {
            SendSheet { store.say("", to: $0.id, about: pap.id) }
        }.feel(.page, page)
        .alert("Change the words", isPresented: $editing) {
            TextField("Say something", text: $words); Button("Save") { store.edit(pap, text: words) }; Button("Cancel", role: .cancel) {}
        }
        .modifier(
            Reporting(on: $reporting, friend: friend, about: pap.who, ref: pap.id.uuidString, words: pap.text, kind: "post") { gone() }
        )
        .modifier(
            Reporting(
                on: $flagging, friend: store.friends.first { $0.id == reported?.byID }, about: reported?.by ?? "", ref: "",
                words: reported?.text, kind: "comment", whom: reported?.byID
            ) {
                if let r = reported { withAnimation { store.unsay(r) } }; reported = nil
            })
    }
    private func gone() {
        let p = pap, own = mine; Feel.play(own ? .tear : .gone); router.back()
        withAnimation(.settle) {
            if !own {
                store.hidePap(p)
            } else if p.posted {
                store.takeDown(p.id)
            } else if let s = store.data.shots.first(where: { $0.id == p.id }) {
                store.remove(s)
            }
        }
    }
    private var menu: some View {
        Menu {
            Button("Send to a friend", systemImage: "paperplane") { sending = true }
            if mine {
                if pap.posted {
                    Button("Change the words", systemImage: "pencil") {
                        words = pap.text ?? ""; editing = true
                    }
                }
                ForEach(pap.posted ? pap.tags ?? [] : []) { n in
                    Button("Take \(n.name)’s name off", systemImage: "person.badge.minus") { withAnimation { store.unname(n, on: pap) } }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { removing = true }
            } else {
                if pap.posted, !store.isNamed(pap) {
                    Button("That’s me, add my name", systemImage: "hand.raised") { withAnimation { store.claim(pap) } }
                }
                Button("Report", systemImage: "flag") { reporting = true }
                Button("Hide this post", systemImage: "eye.slash") { removing = true }
            }
        } label: {
            Image(systemName: "ellipsis")
        }.accessibilityLabel("More")
    }
    private var photos: some View {
        let w = screen.size.width, pics = pap.pics
        return VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) { ForEach(Array(pics.enumerated()), id: \.offset) { i, p in frame(p, w).id(i) } }.scrollTargetLayout()
            }.scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $page).scrollDisabled(pics.count < 2)
                .modifier(Slap(pap: pap) {})
                .overlay(alignment: .bottomTrailing) {
                    if pics.count > 1 {
                        Text("\((page ?? 0) + 1) of \(pics.count)").font(.pen(30)).foregroundStyle(Color.card).shadow(
                            color: .black.opacity(0.7), radius: 4
                        ).contentTransition(.numericText()).padding(.horizontal, 18).padding(.bottom, 10).allowsHitTesting(false)
                    }
                }
                .overlay { StuckOn(pap: pap, size: 50, lead: 18, drop: 20) }.zIndex(1)
        }
    }
    /// The whole photo when it has an ordinary shape. Only very long ones are cropped.
    private func frame(_ p: Pic, _ w: CGFloat) -> some View {
        let s = p.asset.flatMap { UIImage(named: $0)?.size } ?? p.file.flatMap(store.shape) ?? CGSize(width: 4, height: 5)
        let tall =
            pap.pics.map { q -> CGFloat in
                let z = q.file.flatMap(store.shape) ?? s; return z.height / max(1, z.width)
            }.max() ?? 1.25
        let h = w * (pap.posted && pap.asset == nil ? min(1.3, max(0.6, tall)) : 1.2725)
        return Photo(print: p.print()).frame(width: w, height: h)
    }
    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            WhoButton(id: mine ? store.identity.id : pap.owner, name: pap.who) {
                HStack(spacing: 12) {
                    FaceStamp(pap, store, size: 50);
                    Text(mine ? "You" : pap.who).font(.fig(40)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            Text("\(pap.how) \(pap.date.spoken)").font(.pen(30)).foregroundStyle(Color.pencil).lineLimit(1).minimumScaleFactor(0.7)
        }.padding(.horizontal, 20).padding(.top, store.stuck(on: pap).isEmpty && mine ? 12 : 32).zIndex(2)
    }
    /// Who's in it, each with their face, and a way to say who's missing.
    @ViewBuilder private var named: some View {
        let yes = store.names(on: pap).filter(\.ok), wait = mine ? store.names(on: pap).filter { !$0.ok } : []
        VStack(alignment: .leading, spacing: 12) {
            if pap.posted || !yes.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(yes) { n in
                            WhoButton(id: n.id, name: n.name) {
                                chip {
                                    FaceStamp(
                                        n.id == store.identity.id
                                            ? .me : store.friends.first { $0.id == n.id }.map(FaceStamp.Who.friend) ?? .name(n.name),
                                        size: 26);
                                    Text(n.id == store.identity.id ? "You" : n.name)
                                }
                            }
                        }
                        if pap.posted, pap.asset == nil {
                            Button {
                                tagging = true
                            } label: {
                                chip {
                                    Image(systemName: "person.badge.plus").font(.system(size: 15, weight: .medium));
                                    Text(yes.isEmpty ? "Who’s in this?" : "Somebody else?")
                                }
                            }.buttonStyle(Pop())
                        }
                    }.padding(.horizontal, 20).padding(.vertical, 3)
                }.scrollIndicators(.hidden).padding(.horizontal, -20)
            }
            if !wait.isEmpty {
                Text("Waiting for \(wait.map(\.name).formatted(.list(type: .and))) to say yes.").font(.fig(16, .regular)).foregroundStyle(
                    Color.soft)
            }
            if let a = store.asks.first(where: { $0.pap == pap.id }) {
                HStack(spacing: 18) {
                    Text("Is this you?").font(.fig(20)); Spacer();
                    Button {
                        withAnimation { store.answer(a, .yes) }
                    } label: {
                        Text("Yes").frame(minWidth: 44, minHeight: 44)
                    };
                    Button {
                        withAnimation { store.answer(a, .no) }
                    } label: {
                        Text("No").frame(minWidth: 44, minHeight: 44)
                    }
                }.font(.fig(18)).padding(16).background { Stock(.envelope) }
            }
            if pap.taken == true { TakenMark() }
        }
    }
    private func chip<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 7, content: c).font(.fig(16)).foregroundStyle(Color.ink).padding(.leading, 9).padding(.trailing, 14).frame(
            height: 40
        ).background(
            Color.card, in: Capsule()
        ).shadow(color: .ink.opacity(0.14), radius: 2, y: 1)
    }
    @ViewBuilder private var pleas: some View {
        if mine, let w = store.data.pleas?[pap.id.uuidString], !w.isEmpty {
            HStack {
                Text("\(w.formatted(.list(type: .and))) asked you to take this down.").font(.fig(18)); Spacer();
                Button("Delete it") { removing = true }.font(.fig(17)).foregroundStyle(Color.pencil)
            }.padding(18).background { Stock(.envelope) }.padding(.top, 18)
        }
    }
    private var box: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let r = speaking.edit ?? speaking.answer {
                HStack(spacing: 10) {
                    Capsule().fill(Color.flashRed).frame(width: 3, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(
                            speaking.edit != nil
                                ? "Changing your words" : r.byID == store.identity.id ? "Replying to yourself" : "Replying to \(r.by)"
                        ).font(
                            .fig(14)
                        ).foregroundStyle(Color.pencil)
                        Text(r.text).font(.fig(15, .regular)).foregroundStyle(Color.soft).lineLimit(1)
                    }
                    Spacer()
                    Button {
                        withAnimation(.settle) {
                            if speaking.edit != nil { text = "" }; speaking = Speaking()
                        }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.soft).frame(
                            width: 40, height: 40)
                    }.buttonStyle(Dips()).accessibilityLabel("Cancel")
                }.padding(.leading, 10).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Say something", text: $text, axis: .vertical).lineLimit(1...4).focused($typing).font(.fig(17)).padding(
                    .horizontal, 18
                ).padding(.vertical, 12).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                if !mine, speaking == Speaking(), let friend, friend.reachable, !text.trimmed.isEmpty {
                    Button {
                        store.say(text, to: friend.id, about: pap.id); text = ""; typing = false; router.go(.chat(friend.id))
                    } label: {
                        Text("Just \(friend.name)").font(.fig(15)).lineLimit(1).frame(maxWidth: 92, minHeight: 32)
                    }.buttonStyle(.glass).accessibilityLabel("Send privately to \(friend.name)")
                }
                Button {
                    Feel.play(.send)
                    withAnimation(.settle) {
                        if let e = speaking.edit {
                            store.reword(e, text)
                        } else if text.trimmed.isEmoji, speaking.answer == nil, !mine {
                            // One emoji on its own is something you stick on, and you only have one of those.
                            store.stick(text.trimmed, on: pap)
                        } else {
                            store.remark(text, on: pap, re: speaking.answer?.id)
                        };
                        speaking = Speaking()
                    }
                    text = ""
                } label: {
                    Image(systemName: speaking.edit == nil ? "arrow.up" : "checkmark").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(
                            Color.paper
                        ).frame(width: 30, height: 32)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.flashRed).disabled(text.trimmed.isEmpty).accessibilityLabel(
                    speaking.edit == nil ? "Comment" : "Save")
            }
        }.padding(.horizontal, 12).padding(.bottom, 8)
    }
}
