import PhotosUI
import SwiftUI

/// Two people talking. Locked on this phone, opened on theirs.
struct ChatScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Online.self) private var online
    @Environment(\.screen) private var screen
    let id: String
    @State private var text = ""
    @State private var clearing = false
    /// The message you're holding, answering, changing, or passing on.
    @State private var held: Message?
    @State private var reply: Message?
    @State private var edit: Message?
    @State private var passing: Message?
    @State private var faces = false
    @State private var shooting = false
    @State private var choosing = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var pull: (UUID, CGFloat)?
    @State private var flash: UUID?
    @State private var told = Date.distantPast
    @FocusState private var typing: Bool
    private var example: Bool { id == Friend.example.id }
    var body: some View {
        let all = store.chat(id), friend = store.friends.first { $0.id == id } ?? (example ? .example : nil)
        Page {
            ScrollViewReader { to in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        if all.isEmpty { hello(friend?.name ?? "them") }
                        ForEach(Array(all.enumerated()), id: \.element.id) { i, m in
                            if i == 0 || m.date.timeIntervalSince(all[i - 1].date) > 3600 {
                                Text(m.date.spoken.capitalizedFirst).font(.fig(14, .regular)).foregroundStyle(Color.soft).padding(.top, 22)
                                    .padding(.bottom, 8)
                            }
                            row(m, last: i == all.count - 1 || all[i + 1].mine != m.mine, name: friend?.name ?? "", to)
                                .transition(.scale(scale: 0.7, anchor: m.mine ? .bottomTrailing : .bottomLeading).combined(with: .opacity))
                        }
                        if let m = all.last, m.mine {
                            Text(store.isWaiting(m, for: id) ? "On its way" : "Delivered").font(.fig(13, .regular)).foregroundStyle(
                                Color.soft
                            )
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 3)
                        }
                    }.padding(.horizontal, 16).padding(.bottom, 12).animation(.settle, value: all)
                }.defaultScrollAnchor(.bottom).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden).background(
                    Color.paper.ignoresSafeArea())
            }
        } glass: {
            EmptyView()
        }
        .safeAreaBar(edge: .bottom) { composer(friend?.name ?? "them") }
        .overlay { if let held { Lifted(message: held, id: id, name: friend?.name ?? "") { act($0, held) } } }
        .animation(.settle, value: held)
        .toolbar(.hidden, for: .tabBar).toolbar(held == nil ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    if !example { router.go(.friend(id)) }
                } label: {
                    HStack(spacing: 8) {
                        if let friend { FaceStamp(example ? .name(friend.name) : .friend(friend), size: 32) };
                        Text(friend?.name ?? "").font(.fig(18)).foregroundStyle(Color.ink)
                    }
                }.buttonStyle(.plain)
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
        .sheet(item: $passing) { m in PassOn(message: m, but: id) }
        .fullScreenCover(isPresented: $shooting) {
            QuickCamera { u in
                shooting = false; if let u { store.send(u, to: id, reply: reply?.id); reply = nil }
            }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $choosing, selection: $picked, maxSelectionCount: 8, matching: .images)
        .onChange(of: picked) { _, p in if !p.isEmpty { send(p) } }
        .onAppear {
            if example, store.chat(id).isEmpty { store.data.chats = (store.data.chats ?? [:]).merging([id: Message.examples(.now)]) { $1 } }
            store.saw(id)
            #if DEBUG
                if Camera.testScreen == "hold" { held = all.first { $0.mine && $0.reply != nil } }
            #endif
        }
        .onChange(of: text) { _, t in
            if !t.isEmpty, -told.timeIntervalSinceNow > 2.5 { told = .now; store.tell?(id, true) }
        }
        .task { await online.listen() }
        .task {
            while !Task.isCancelled {
                if -told.timeIntervalSinceNow > 5 { store.tell?(id, false) }; try? await Task.sleep(for: .seconds(5))
            }
        }
        .onChange(of: all.count) { _, _ in store.saw(id) }
        .sensoryFeedback(.impact(weight: .light), trigger: all.count).sensoryFeedback(.impact(weight: .medium), trigger: held?.id)
        .sensoryFeedback(.selection, trigger: reply?.id)
    }

    // MARK: Writing
    private func composer(_ n: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            peek
            if let m = edit ?? reply {
                HStack(spacing: 10) {
                    Capsule().fill(Color.flashRed).frame(width: 3, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(edit != nil ? "Changing your words" : m.mine ? "Answering yourself" : "Answering \(n)").font(.fig(14))
                            .foregroundStyle(
                                Color.pencil)
                        Text(m.short).font(.fig(15, .regular)).foregroundStyle(Color.soft).lineLimit(1)
                    }
                    Spacer()
                    Button {
                        withAnimation(.settle) {
                            if edit != nil { text = "" }; edit = nil; reply = nil
                        }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.soft).frame(
                            width: 40, height: 40)
                    }.buttonStyle(.plain).accessibilityLabel("Cancel")
                }.padding(.leading, 10).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if faces { tray }
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button("Choose photos", systemImage: "photo") { choosing = true }
                    Button("Take a photo", systemImage: "camera") { shooting = true }
                    Button("Send your face", systemImage: "face.smiling") {
                        typing = false; withAnimation(.settle) { faces.toggle() }
                    }
                } label: {
                    Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundStyle(Color.ink).frame(
                        width: 30, height: 32)
                }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Photos and stickers")
                TextField("Message", text: $text, axis: .vertical).lineLimit(1...5).focused($typing).font(.fig(17)).padding(.horizontal, 18)
                    .padding(.vertical, 12).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                Button {
                    if let e = edit { store.reword(e, text, in: id) } else { store.say(text, to: id, reply: reply?.id) }
                    text = "";
                    withAnimation(.settle) {
                        edit = nil; reply = nil
                    }
                } label: {
                    Image(systemName: edit == nil ? "arrow.up" : "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(
                        Color.paper
                    ).frame(width: 30, height: 32)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.flashRed).disabled(text.trimmed.isEmpty).accessibilityLabel(
                    edit == nil ? "Send" : "Save")
            }
        }.padding(.horizontal, 12).padding(.bottom, 8).background {
            LinearGradient(
                stops: [.init(color: .paper.opacity(0), location: 0), .init(color: .paper, location: 0.35)], startPoint: .top,
                endPoint: .bottom
            )
            .padding(.top, -22).ignoresSafeArea().allowsHitTesting(false)
        }
    }
    /// They're here. Their face leans in over the box, and talks when they type.
    @ViewBuilder private var peek: some View {
        if let h = store.isHere(id), let f = store.friends.first(where: { $0.id == id }) {
            HStack(alignment: .bottom, spacing: 4) {
                FaceStamp(friend: f, size: 58, lively: true).rotationEffect(.degrees(5))
                if h.typing { Dots().transition(.scale(scale: 0.4, anchor: .bottomLeading).combined(with: .opacity)) }
            }.padding(.leading, 12).padding(.bottom, -14).transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityElement()
                .accessibilityLabel(h.typing ? "\(f.name) is typing" : "\(f.name) is here")
        }
    }
    /// Your own pictures, sent as stickers. Nobody else can send your face.
    private var tray: some View {
        let mine = [store.data.flip].compactMap { $0 } + (store.data.flips ?? [])
        return ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(mine, id: \.self) { f in
                    Button {
                        store.send(f, to: id, reply: reply?.id);
                        withAnimation(.settle) {
                            faces = false; reply = nil
                        }
                    } label: {
                        FaceStamp(.flip(f), size: 84, lively: true)
                    }.buttonStyle(.plain).accessibilityLabel("Send this picture of you")
                }
                Button {
                    router.go(.picture)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "video").font(.system(size: 20));
                        Text(mine.isEmpty ? "Film your face" : "Film one").font(.fig(14))
                    }.foregroundStyle(Color.ink).frame(width: 96, height: 96).overlay(Ring().stroke(Color.ink, lineWidth: 1.5))
                }.buttonStyle(.plain)
            }.padding(.horizontal, 10).padding(.vertical, 6)
        }.scrollIndicators(.hidden).transition(.move(edge: .bottom).combined(with: .opacity))
    }
    private func send(_ p: [PhotosPickerItem]) {
        let r = reply?.id; picked = []; withAnimation { reply = nil }
        Task { @MainActor in
            for i in p {
                if let d = try? await i.loadTransferable(type: Data.self), let u = UIImage(data: d) { store.send(u, to: id, reply: r) }
            }
        }
    }
    private func act(_ a: Lifted.Act, _ m: Message) {
        held = nil
        switch a {
        case .none: break
        case .mark(let e): store.mark(m, e, in: id)
        case .reply: edit = nil; reply = m; typing = true
        case .copy:
            if let u = m.flip == nil ? m.file.flatMap(store.image) : nil {
                UIPasteboard.general.image = u
            } else {
                UIPasteboard.general.string = m.text
            }
        case .pass: passing = m
        case .edit: reply = nil; edit = m; text = m.text; typing = true
        case .unsend: withAnimation(.settle) { store.unsend(m, in: id) }
        case .forget: withAnimation(.settle) { store.forget(m, in: id) }
        }
    }

    // MARK: Reading
    private func hello(_ n: String) -> some View {
        VStack(spacing: 8) {
            Text("Say something.").font(.fig(40)).tracking(-1.5)
            Text("Only you and \(n) can read this. Not even Papped can.").font(.fig(17, .regular)).foregroundStyle(Color.soft)
                .multilineTextAlignment(.center)
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity).padding(.top, 150).padding(.horizontal, 30)
    }
    /// Tap twice for a heart, hold for everything, pull sideways to answer.
    private func row(_ m: Message, last: Bool, name: String, _ to: ScrollViewProxy) -> some View {
        let x = pull?.0 == m.id ? pull?.1 ?? 0 : 0
        return VStack(alignment: m.mine ? .trailing : .leading, spacing: 3) {
            if let r = m.reply {
                let of = store.chat(id).first { $0.id == r }
                Button {
                    withAnimation(.settle) { to.scrollTo(r, anchor: .center) }; flash = r
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1)); withAnimation { flash = nil }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Capsule().fill(Color.ink.opacity(0.3)).frame(width: 2.5, height: 17)
                        Text(of?.short ?? "A message that's gone").font(.fig(14, .regular)).foregroundStyle(Color.soft).lineLimit(1)
                    }
                }.buttonStyle(.plain).padding(.horizontal, 8).padding(.top, 8).disabled(of == nil).accessibilityLabel(
                    "Answering: \(of?.short ?? "a message that's gone")")
            }
            Bubble(message: m, last: last).scaleEffect(flash == m.id ? 1.06 : 1)
                .overlay(alignment: m.mine ? .bottomLeading : .bottomTrailing) { marks(m) }
                .onTapGesture(count: 2) { store.mark(m, "❤️", in: id) }
                .onTapGesture {
                    if let p = m.pap.flatMap(store.pap) {
                        router.go(.pap(p))
                    } else if m.flip == nil, let f = m.file {
                        router.go(.photo(Print(id: f.uuidString, file: f)))
                    }
                }
                .onLongPressGesture(minimumDuration: 0.3) {
                    typing = false; held = m
                }
                .accessibilityAction(named: "React, reply and more") { held = m }
            if m.edited == true { Text("changed").font(.fig(12, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 6) }
        }.frame(maxWidth: screen.size.width * 0.76, alignment: m.mine ? .trailing : .leading).frame(
            maxWidth: .infinity, alignment: m.mine ? .trailing : .leading
        ).padding(.bottom, (last ? 7 : 0) + (m.marks?.isEmpty == false ? 12 : 0)).offset(x: x)
            .background(alignment: .leading) {
                Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(x > 55 ? Color.flashRed : Color.soft).opacity(x / 55)
                    .scaleEffect(
                        x > 55 ? 1.15 : 0.9
                    ).padding(.leading, 4)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onChanged { g in
                    let w = g.translation.width; guard w > 0, w > abs(g.translation.height) * 1.6 else { return };
                    pull = (m.id, min(80, (w - 24) * 0.75))
                }.onEnded { _ in
                    if let p = pull, p.0 == m.id, p.1 > 55 { edit = nil; reply = m; typing = true }; withAnimation(.settle) { pull = nil }
                }
            ).id(m.id)
    }
    private var who: FaceStamp.Who { store.friends.first { $0.id == id }.map(FaceStamp.Who.friend) ?? .name(Friend.example.name) }
    @ViewBuilder private func marks(_ m: Message) -> some View {
        if let k = m.marks, !k.isEmpty {
            HStack(spacing: -5) {
                ForEach([k["them"], k["me"]].compactMap { $0 }, id: \.self) { e in
                    Text(e).font(.system(size: 17)).padding(5).background(Color.card, in: Circle()).shadow(
                        color: .ink.opacity(0.22), radius: 2, y: 1
                    )
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }.rotationEffect(.degrees(m.mine ? -7 : 7)).offset(x: m.mine ? -12 : 12, y: 16).allowsHitTesting(false).accessibilityLabel(
                "Reactions: " + k.values.joined(separator: " "))
        }
    }
}

/// What was said: words, a photo, a post, or somebody's face.
struct Bubble: View {
    @Environment(Store.self) private var store
    let message: Message
    var last = true
    var body: some View {
        let m = message
        VStack(alignment: m.mine ? .trailing : .leading, spacing: 5) {
            if let p = m.pap.flatMap(store.pap) { print(p.pic.print(), 130) }
            if let f = m.flip {
                FaceStamp(.flip(f), size: 132, lively: true).padding(4).accessibilityElement().accessibilityLabel(
                    "A moving picture of them")
            } else if let f = m.file {
                print(Print(id: f.uuidString, file: f), 190)
            }
            if m.isLoud {
                Text(m.text).font(.system(size: 54)).padding(.vertical, 2)
            } else if !m.text.isEmpty {
                Text(words).font(.fig(17, .regular)).foregroundStyle(m.mine ? Color.card : Color.ink).tint(
                    m.mine ? Color.card : Color.pencil
                )
                .padding(.horizontal, 15).padding(.vertical, 10)
                .background(
                    m.mine ? Color.flashRed : Color.card,
                    in: UnevenRoundedRectangle(
                        topLeadingRadius: 20, bottomLeadingRadius: !m.mine && last ? 5 : 20, bottomTrailingRadius: m.mine && last ? 5 : 20,
                        topTrailingRadius: 20))
            }
        }
    }
    private func print(_ p: Print, _ w: CGFloat) -> some View {
        Photo(print: p).frame(width: w, height: w * 1.25).padding(6).padding(.bottom, 8).background(Color.card).shadow(
            color: .ink.opacity(0.22), radius: 6, y: 4
        ).rotationEffect(.degrees(message.mine ? 1.5 : -1.5)).padding(6).accessibilityElement().accessibilityLabel("Photo")
    }
    /// Links can be tapped.
    private var words: AttributedString {
        var a = AttributedString(message.text)
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return a }
        for r in d.matches(in: message.text, range: NSRange(message.text.startIndex..., in: message.text)) {
            guard let u = r.url, ["http", "https"].contains(u.scheme ?? ""), let s = Range(r.range, in: message.text),
                let t = Range(s, in: a)
            else { continue }
            a[t].link = u; a[t].underlineStyle = .single
        }
        return a
    }
}

/// One message, held up, with everything you can do to it.
private struct Lifted: View {
    enum Act { case none, mark(String), reply, copy, pass, edit, unsend, forget }
    @Environment(Store.self) private var store
    let message: Message
    let id: String
    let name: String
    var act: (Act) -> Void
    var body: some View {
        let m = message, side: HorizontalAlignment = m.mine ? .trailing : .leading
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Color.paper.opacity(0.55)).ignoresSafeArea().onTapGesture { act(.none) }
                .accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            VStack(alignment: side, spacing: 14) {
                EmojiStrip(chosen: m.marks?["me"], face: true) { act(.mark($0)) }
                Bubble(message: m).frame(maxWidth: 300, maxHeight: 300, alignment: m.mine ? .trailing : .leading).fixedSize(
                    horizontal: false, vertical: m.file == nil && m.text.count < 280
                )
                .clipped(antialiased: false).allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 0) {
                    item("Reply", "arrowshape.turn.up.left", .reply)
                    if m.flip == nil { item("Copy", "doc.on.doc", .copy) }
                    if store.friends.count > 1, m.flip == nil || m.mine { item("Send to someone else", "paperplane", .pass) }
                    share
                    if m.mine, !m.text.isEmpty { item("Change the words", "pencil", .edit) }
                    if m.mine {
                        item("Unsend", "arrow.uturn.backward", .unsend, red: true)
                    } else {
                        item("Delete for me", "trash", .forget, red: true)
                    }
                }.frame(width: 250).padding(.vertical, 6).glassEffect(.regular, in: .rect(cornerRadius: 24))
                Text(m.date.spoken.capitalizedFirst + (m.mine ? (store.isWaiting(m, for: id) ? ", on its way" : ", delivered") : "")).font(
                    .fig(14, .regular)
                )
                .foregroundStyle(Color.soft).padding(.horizontal, 8)
            }.frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading).padding(.horizontal, 18)
        }.transition(.opacity)
    }
    @ViewBuilder private var share: some View {
        if message.flip == nil, let u = message.file.flatMap(store.image) {
            ShareLink(item: Image(uiImage: u), preview: SharePreview("Photo", image: Image(uiImage: u))) {
                line("Share", "square.and.arrow.up", false)
            }.buttonStyle(.plain)
        } else if !message.text.isEmpty {
            ShareLink(item: message.text) { line("Share", "square.and.arrow.up", false) }.buttonStyle(.plain)
        }
    }
    private func item(_ t: String, _ i: String, _ a: Act, red: Bool = false) -> some View {
        Button {
            act(a)
        } label: {
            line(t, i, red)
        }.buttonStyle(.plain)
    }
    private func line(_ t: String, _ i: String, _ red: Bool) -> some View {
        HStack {
            Text(t).font(.fig(17)); Spacer(); Image(systemName: i).font(.system(size: 16))
        }.foregroundStyle(red ? Color.flashRed : Color.ink)
            .padding(.horizontal, 20).frame(height: 46).contentShape(Rectangle())
    }
}

/// Who else should get it.
private struct PassOn: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let message: Message
    let but: String
    @State private var sent: Set<String> = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Send it to").font(.fig(40)).tracking(-1.6).padding(.top, 30)
                ForEach(store.friends.filter { $0.id != but && $0.card != nil }) { f in
                    HStack(spacing: 14) {
                        FaceStamp(friend: f, size: 48); Text(f.name).font(.fig(20)); Spacer()
                        Button(sent.contains(f.id) ? "Sent" : "Send") {
                            store.forward(message, to: f.id); withAnimation { _ = sent.insert(f.id) }
                        }.font(.fig(16)).buttonStyle(.glassProminent).tint(.flashRed).disabled(sent.contains(f.id))
                    }
                }
            }.foregroundStyle(Color.ink).padding(.horizontal, 22)
        }.background(Color.paper.ignoresSafeArea()).presentationDetents([.medium, .large]).sensoryFeedback(.success, trigger: sent)
    }
}

/// Three dots that take turns.
private struct Dots: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: calm)) { t in
            let n = Int(t.date.timeIntervalSinceReferenceDate / 0.24) % 4
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in Circle().fill(Color.ink.opacity(n == i ? 0.85 : 0.3)).frame(width: 8, height: 8).offset(y: n == i ? -3 : 0) }
            }.padding(.horizontal, 15).padding(.vertical, 13).background(Color.card, in: Capsule())
        }.padding(.bottom, 22)
    }
}
