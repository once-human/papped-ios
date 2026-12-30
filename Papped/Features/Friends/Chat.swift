import SwiftUI

/// A friend's live face, small, the way it looks on their pass.
struct FaceStamp: View {
    @Environment(Store.self) private var store
    let friend: Friend
    var size: CGFloat = 54
    var body: some View {
        ZStack {
            Color.envelope
            if let p = friend.portrait {
                Photo(print: Print(id: p.uuidString, file: p, focus: .init(x: 0.5, y: 0.3)))
            } else {
                Text(friend.name.prefix(1)).font(.pen(size * 0.8)).foregroundStyle(Color.ink)
            }
        }.frame(width: size, height: size * 1.18).padding(3).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 2, y: 1)
            .accessibilityHidden(true)
    }
}

/// Two people talking. Locked on this phone, opened on theirs.
struct ChatScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: String
    @State private var text = ""
    @State private var clearing = false
    @FocusState private var typing: Bool
    var body: some View {
        let all = store.chat(id), friend = store.friends.first { $0.id == id }
        Page {
            ScrollView {
                LazyVStack(spacing: 3) {
                    if all.isEmpty { hello(friend?.name ?? "them") }
                    ForEach(Array(all.enumerated()), id: \.element.id) { i, m in
                        if i == 0 || m.date.timeIntervalSince(all[i - 1].date) > 3600 {
                            Text(m.date.spoken.capitalizedFirst).font(.fig(14, .regular)).foregroundStyle(Color.soft).padding(.top, 22)
                                .padding(.bottom, 8)
                        }
                        bubble(m, last: i == all.count - 1 || all[i + 1].mine != m.mine)
                    }
                    if let m = all.last, m.mine {
                        Text(store.isWaiting(m, for: id) ? "On its way" : "Delivered").font(.fig(13, .regular)).foregroundStyle(Color.soft)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 3)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 12)
            }.defaultScrollAnchor(.bottom).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden).background(
                Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
        .safeAreaInset(edge: .bottom) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message", text: $text, axis: .vertical).lineLimit(1...5).focused($typing).font(.fig(17)).padding(.horizontal, 18)
                    .padding(.vertical, 12).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                Button {
                    store.say(text, to: id); text = ""
                } label: {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.paper).frame(
                        width: 30, height: 32)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.flashRed).disabled(text.trimmed.isEmpty).accessibilityLabel(
                    "Send")
            }.padding(.horizontal, 12).padding(.bottom, 8)
        }
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button(friend?.name ?? "") { router.go(.friend(id)) }.font(.fig(18)).foregroundStyle(Color.ink)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Clear this chat", systemImage: "trash", role: .destructive) { clearing = true }
                } label: {
                    Image(systemName: "ellipsis")
                }.accessibilityLabel("More")
            }
        }
        .confirmationDialog("Clear this chat from your phone? They keep theirs.", isPresented: $clearing, titleVisibility: .visible) {
            Button("Clear it", role: .destructive) { withAnimation { store.forgetChat(id) } }
        }
        .onAppear { store.saw(id) }.onChange(of: all.count) { _, _ in store.saw(id) }
        .sensoryFeedback(.impact(weight: .light), trigger: all.count)
    }
    private func hello(_ n: String) -> some View {
        VStack(spacing: 8) {
            Text("Say something.").font(.fig(40)).tracking(-1.5)
            Text("Only you and \(n) can read this. Not even Papped can.").font(.fig(17, .regular)).foregroundStyle(Color.soft)
                .multilineTextAlignment(.center)
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity).padding(.top, 150).padding(.horizontal, 30)
    }
    private func bubble(_ m: Message, last: Bool) -> some View {
        VStack(alignment: m.mine ? .trailing : .leading, spacing: 5) {
            if let p = m.pap.flatMap(store.pap) {
                Button {
                    router.go(.pap(p))
                } label: {
                    Photo(print: p.pic.print()).frame(width: 130, height: 162).padding(6).background(Color.card).shadow(
                        color: .ink.opacity(0.22), radius: 6, y: 4
                    ).rotationEffect(.degrees(m.mine ? 1.5 : -1.5))
                }.buttonStyle(.plain).padding(6).accessibilityLabel("The photo this is about")
            }
            Text(m.text).font(.fig(17, .regular)).foregroundStyle(m.mine ? Color.card : Color.ink).padding(.horizontal, 15).padding(
                .vertical, 10
            )
            .background(
                m.mine ? Color.flashRed : Color.card,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 20, bottomLeadingRadius: !m.mine && last ? 5 : 20, bottomTrailingRadius: m.mine && last ? 5 : 20,
                    topTrailingRadius: 20)
            )
            .contextMenu { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text } }
        }.frame(maxWidth: screen.size.width * 0.76, alignment: m.mine ? .trailing : .leading).frame(
            maxWidth: .infinity, alignment: m.mine ? .trailing : .leading
        ).padding(.bottom, last ? 7 : 0)
    }
}
