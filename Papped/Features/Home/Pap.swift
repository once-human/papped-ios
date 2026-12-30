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
    @State private var telling = false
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
                    if mine { circles }
                    pleas
                    talk
                    Color.clear.frame(height: 24)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).ignoresSafeArea(edges: .top).background(
                Color.paper.ignoresSafeArea())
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
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let friend {
                ToolbarItem(placement: .topBarTrailing) { Button("Profile") { router.go(.friend(friend.id)) } };
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            if pap.asset == nil { ToolbarItem(placement: .topBarTrailing) { menu } }
        }
        .confirmationDialog(
            mine ? "Delete this? It goes from your friends' phones too." : "Hide this post? \(pap.who) isn't told.", isPresented: $removing,
            titleVisibility: .visible
        ) {
            Button(mine ? "Delete it" : "Hide it", role: .destructive) { gone() }
        }
        .confirmationDialog("Who is it? Only they'll be told.", isPresented: $telling, titleVisibility: .visible) {
            ForEach(store.friends.filter { $0.id != pap.owner && $0.card != nil }.prefix(12)) { f in Button(f.name) { store.nudge(f, pap) }
            }
        }
        .alert("Change the words", isPresented: $editing) {
            TextField("Say something", text: $words); Button("Save") { store.edit(pap, text: words) }; Button("Cancel", role: .cancel) {}
        }
        .modifier(Reporting(on: $reporting, friend: friend, about: pap.who, ref: pap.id.uuidString, words: pap.text) { gone() })
        .modifier(
            Reporting(
                on: $flagging, friend: store.friends.first { $0.id == reported?.byID }, about: reported?.by ?? "", ref: "",
                words: reported?.text
            ) {
                if let r = reported { withAnimation { store.unsay(r) } }; reported = nil
            })
    }
    private func gone() {
        let p = pap, own = mine; router.back()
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
            if mine {
                if pap.posted {
                    Button("Change the words", systemImage: "pencil") {
                        words = pap.text ?? ""; editing = true
                    }
                }
                ForEach(pap.posted ? pap.tags ?? [] : []) { n in
                    Button("Take \(n.name)'s name off", systemImage: "person.badge.minus") { withAnimation { store.unname(n, on: pap) } }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { removing = true }
            } else {
                if pap.posted, !store.isNamed(pap) {
                    Button("That's me, add my name", systemImage: "hand.raised") { withAnimation { store.claim(pap) } }
                }
                if store.friends.count > 1 { Button("Tell a friend they're in this", systemImage: "bubble") { telling = true } }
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
                .overlay { GreaseRing(on: store.isCircled(pap), width: 8).padding(26) }
                .onTapGesture(count: 2) { if !mine { store.circle(pap) } }
                .overlay(alignment: .bottomLeading) { StuckOn(pap: pap, size: 62).padding(.leading, 18).offset(y: 22) }.zIndex(1)
            if pics.count > 1 { Text("\((page ?? 0) + 1) of \(pics.count)").font(.pen(30)).foregroundStyle(Color.pencil).padding(.top, 8) }
        }
    }
    /// The whole photo when it has an ordinary shape. Only very long ones are cropped.
    private func frame(_ p: Pic, _ w: CGFloat) -> some View {
        let s = p.asset.flatMap { UIImage(named: $0)?.size } ?? p.file.flatMap { store.image($0)?.size } ?? CGSize(width: 4, height: 5)
        let tall =
            pap.pics.map { q -> CGFloat in
                let z = q.file.flatMap { store.image($0)?.size } ?? s; return z.height / max(1, z.width)
            }.max() ?? 1.25
        let h = w * (pap.posted && pap.asset == nil ? min(1.4, max(0.6, tall)) : 1.2725)
        return Photo(print: p.print()).frame(width: w, height: h)
    }
    private var heading: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 12) {
                    FaceStamp(pap, store, size: 56);
                    Text(mine ? "You" : pap.who).font(.fig(50)).tracking(-2.2).lineLimit(1).minimumScaleFactor(0.6)
                }
                Text("\(pap.how) \(pap.date.spoken)").font(.pen(30)).foregroundStyle(Color.pencil).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 6)
            if !mine { StickButton(pap: pap); CircleButton(pap: pap) }
        }.padding(.horizontal, 20).padding(.top, store.stuck(on: pap).isEmpty ? 14 : 34).zIndex(2)
    }
    @ViewBuilder private var named: some View {
        let yes = store.names(on: pap).filter(\.ok), wait = mine ? store.names(on: pap).filter { !$0.ok } : []
        VStack(alignment: .leading, spacing: 8) {
            if !yes.isEmpty {
                Text("with \(yes.map { $0.id == store.identity.id ? "you" : $0.name }.formatted(.list(type: .and)))").font(.fig(18))
            }
            if !wait.isEmpty {
                Text("Waiting for \(wait.map(\.name).formatted(.list(type: .and))) to say yes.").font(.fig(16, .regular)).foregroundStyle(
                    Color.soft)
            }
            if let a = store.asks.first(where: { $0.pap == pap.id }) {
                HStack(spacing: 18) {
                    Text("Is this you?").font(.fig(20)); Spacer(); Button("Yes") { withAnimation { store.answer(a, .yes) } };
                    Button("No") { withAnimation { store.answer(a, .no) } }
                }.font(.fig(18)).padding(16).background(Color.envelope)
            }
            if pap.taken == true { TakenMark() }
        }
    }
    @ViewBuilder private var circles: some View {
        let by = store.circledBy(pap.id)
        if !by.isEmpty {
            Text("Circled by \(by.formatted(.list(type: .and))).").font(.fig(17, .regular)).foregroundStyle(Color.soft).padding(
                .horizontal, 20
            ).padding(.top, 10)
        }
    }
    @ViewBuilder private var pleas: some View {
        if mine, let w = store.data.pleas?[pap.id.uuidString], !w.isEmpty {
            HStack {
                Text("\(w.formatted(.list(type: .and))) asked you to take this down.").font(.fig(18)); Spacer();
                Button("Delete it") { removing = true }.font(.fig(17)).foregroundStyle(Color.pencil)
            }.padding(18).background(Color.envelope).padding(.top, 18)
        }
    }
    @ViewBuilder private var talk: some View {
        let all = store.said(on: pap)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(all) { r in
                    let own = r.byID == store.identity.id
                    HStack(alignment: .top, spacing: 12) {
                        FaceStamp(own ? .me : store.friends.first { $0.id == r.byID }.map(FaceStamp.Who.friend) ?? .name(r.by), size: 40);
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(own ? "You" : r.by).font(.fig(17, .semibold));
                                Text(r.date.formatted(.relative(presentation: .named))).font(.fig(13, .regular)).foregroundStyle(Color.soft)
                            }
                            Text(r.text).font(.fig(18, .regular))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).transition(.opacity)
                        .contextMenu {
                            if own || mine {
                                Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.unsay(r) } }
                            }
                            if !own {
                                Button("Report", systemImage: "flag") {
                                    reported = r; flagging = true
                                }
                            }
                        }
                }
            }.padding(.horizontal, 20).padding(.top, 30)
        }
    }
    private var box: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Say something", text: $text, axis: .vertical).lineLimit(1...4).focused($typing).font(.fig(17)).padding(
                .horizontal, 18
            ).padding(.vertical, 12).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
            if !mine, let friend, friend.card != nil, !text.trimmed.isEmpty {
                Button {
                    store.say(text, to: friend.id, about: pap.id); text = ""; typing = false; router.go(.chat(friend.id))
                } label: {
                    Text("Just \(friend.name)").font(.fig(15)).lineLimit(1).frame(maxWidth: 92, minHeight: 32)
                }.buttonStyle(.glass).accessibilityLabel("Send privately to \(friend.name)")
            }
            Button {
                withAnimation(.settle) { store.remark(text, on: pap) }; text = ""
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.paper).frame(
                    width: 30, height: 32)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.flashRed).disabled(text.trimmed.isEmpty).accessibilityLabel(
                "Comment")
        }.padding(.horizontal, 12).padding(.bottom, 8)
    }
}
