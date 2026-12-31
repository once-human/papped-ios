import PhotosUI
import SwiftUI
import Vision

/// A photo you're about to post, and whether it came straight from the camera in this app.
struct Pick: Identifiable, Equatable {
    var id: String; var image: UIImage; var taken: Bool; var faces: [CGRect] = []
    static func == (a: Pick, b: Pick) -> Bool { a.id == b.id && a.faces == b.faces }
}

/// Where a post starts: your gallery, or something you took here.
struct PostScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Pull.self) private var pull
    @Environment(\.screen) private var screen
    @State private var items: [PhotosPickerItem] = []
    @State private var mine: [UUID] = []
    @State private var gallery = Gallery()
    @State private var chosen: [String] = []
    @State private var loading = false
    @State private var refused = false
    /// How many wouldn't open, usually because they're in iCloud and there's no signal.
    @State private var missing = 0
    private var count: Int { items.count + mine.count + chosen.count }
    var body: some View {
        // Photos taken in Papped, newest first. Undeveloped film stays a surprise.
        let film = store.data.shots.filter { $0.stage != .roll && !$0.ofMe && $0.example != true }.reversed().prefix(30)
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text("Post").font(.fig(84)).tracking(-4.6); Spacer()
                    Button {
                        router.hidePhotos(pull)
                    } label: {
                        Image(systemName: "chevron.down").font(.system(size: 18, weight: .semibold)).frame(width: 30, height: 32)
                    }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Close")
                }.padding(.horizontal, 20).contentShape(Rectangle()).gesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged {
                        pull.move(max(0, $0.translation.height), screen.size.height)
                    }.onEnded { router.let(go: $0, pull) })
                HStack(spacing: 10) {
                    way("Take one", "camera") {
                        router.hidePhotos(pull); if router.capture == nil { router.open(.camera(nil)) }
                    }
                    way("Write an article", "doc.richtext") { router.go(.make) }
                }.padding(.horizontal, 20).padding(.top, 8)
                if !film.isEmpty {
                    Sideways {
                        HStack(spacing: 12) {
                            ForEach(Array(film)) { s in
                                let on = mine.contains(s.id)
                                Button {
                                    withAnimation(.quick) {
                                        if on { mine.removeAll { $0 == s.id } } else if count < Negative.most { mine.append(s.id) }
                                    }
                                } label: {
                                    Photo(print: store.print(s)).frame(width: 74, height: 94).padding(5).padding(.bottom, 9).background {
                                        Stock(.card)
                                    }.overlay { GreaseRing(on: on, width: 4).padding(10) }.shadow(
                                        color: .ink.opacity(0.25), radius: 4, y: 3)
                                }.buttonStyle(Dips()).accessibilityLabel("\(s.who), taken in Papped").accessibilityAddTraits(
                                    on ? .isSelected : [])
                            }
                        }.padding(.horizontal, 20).padding(.vertical, 14)
                    }.scrollIndicators(.hidden)
                }
                if gallery.open {
                    GalleryGrid(gallery: gallery, chosen: $chosen, room: Negative.most - mine.count - items.count).ignoresSafeArea(
                        edges: .bottom)
                } else {
                    if gallery.status == .notDetermined || gallery.status == .denied {
                        Button {
                            if gallery.status == .denied, let u = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(u)
                            } else {
                                Task {
                                    await gallery.ask(); if gallery.open { items = [] }
                                }
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Show my whole gallery here").font(.fig(18))
                                    Text("With albums. Nothing leaves your phone until you post it.").font(.fig(14, .regular))
                                        .foregroundStyle(Color.soft)
                                }
                                Spacer(); Image(systemName: "chevron.right").foregroundStyle(Color.soft)
                            }.padding(.horizontal, 20).padding(.vertical, 12).contentShape(Rectangle())
                        }.buttonStyle(Dips())
                    }
                    PhotosPicker(
                        selection: $items, maxSelectionCount: max(1, Negative.most - mine.count), selectionBehavior: .continuousAndOrdered,
                        matching: .all(of: [.images, .not(.screenshots)]), preferredItemEncoding: .current
                    ) { EmptyView() }
                    .photosPickerStyle(.inline).photosPickerDisabledCapabilities([.selectionActions, .collectionNavigation])
                    .photosPickerAccessoryVisibility(.hidden, edges: .all)
                    .padding(.top, film.isEmpty ? 14 : 0).ignoresSafeArea(edges: .bottom)
                }
            }
            if count > 0 {
                Button {
                    next()
                } label: {
                    ZStack {
                        Text(count == 1 ? "Next" : "Next, with \(count)").opacity(loading ? 0 : 1);
                        if loading { ProgressView().tint(.white) }
                    }.font(.fig(18)).foregroundStyle(Color.card).frame(maxWidth: .infinity, minHeight: 42)
                }.buttonStyle(.glassProminent).tint(.flashRed).disabled(loading).padding(.horizontal, 22).padding(.bottom, 14).transition(
                    .opacity)
            }
        }.foregroundStyle(Color.ink).onPaper().animation(.settle, value: count > 0)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .alert("That one was made with AI", isPresented: $refused) {
                Button("OK") {}
            } message: {
                Text("The photo says so itself, in its details. Papped is for things that happened.")
            }
            .alert(
                missing == 1 ? "One photo didn’t open" : "\(missing) photos didn’t open",
                isPresented: Binding(get: { missing > 0 }, set: { if !$0 { missing = 0 } })
            ) {
                Button("OK") {}
            } message: {
                Text("They may still be in iCloud. Try again when you have a signal.")
            }
            .onChange(of: router.composed) { _, _ in
                items = []; mine = []; chosen = []
            }
            .onAppear { gallery.load() }
    }
    private func way(_ t: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Label(t, systemImage: icon).font(.fig(16)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 50)
                .overlay(Capsule().stroke(Color.ink, lineWidth: 1.5)).contentShape(Capsule())
        }.buttonStyle(Dips())
    }
    /// Photos made by AI tools usually say so in their own details. It won't catch one that has had them stripped.
    static func isMade(_ d: Data) -> Bool { d.range(of: Data("digitalsourcetype/trainedAlgorithmicMedia".utf8)) != nil }
    private func next() {
        loading = true
        Task { @MainActor in
            var out = mine.compactMap { id in store.image(id).map { Pick(id: id.uuidString, image: $0, taken: true) } }, made = false,
                lost = 0
            for (n, i) in items.enumerated() {
                guard let d = try? await i.loadTransferable(type: Data.self) else { lost += 1; continue }
                if Self.isMade(d) { made = true; continue }
                // Shrunk once, here, so a dozen huge photos don't fill the phone's memory.
                if let u = await Task.detached(operation: { UIImage(data: d).flatMap { Negative.save($0)?.0 } }).value {
                    out.append(Pick(id: "\(n)-\(i.itemIdentifier ?? "")", image: u, taken: false))
                }
            }
            for id in chosen {
                guard let d = await Gallery.data(id) else { lost += 1; continue }; if Self.isMade(d) { made = true; continue }
                if let u = await Task.detached(operation: { UIImage(data: d).flatMap { Negative.save($0)?.0 } }).value {
                    out.append(Pick(id: id, image: u, taken: false))
                }
            }
            for k in out.indices { let u = out[k].image; out[k].faces = await Task.detached { Self.faces(u) }.value }
            loading = false; if made { refused = true } else { missing = lost }; if made || lost > 0 { Feel.play(.no) }
            if !out.isEmpty { router.picks = out; router.go(.compose) }
        }
    }
    nonisolated static func faces(_ u: UIImage) -> [CGRect] {
        guard let c = u.cgImage else { return [] }
        let r = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cgImage: c, orientation: .up).perform([r])
        return (r.results ?? []).map(\.boundingBox).filter { $0.width > 0.035 }.prefix(12).map {
            CGRect(x: $0.minX, y: 1 - $0.maxY, width: $0.width, height: $0.height)
        }
    }
}

/// The words, and who's in it. Nobody's name goes on until they say yes.
struct ComposeScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var text = ""
    @State private var with: [Friend] = []
    @State private var tapped: Spot?
    @State private var named: [String: Friend] = [:]
    /// Friends it might be. Only a guess until you say so.
    @State private var guesses: [String: Friend] = [:]
    @State private var sent = false
    @FocusState private var writing: Bool
    private struct Spot: Identifiable { let id: String }
    var body: some View {
        let picks = router.picks
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 14) { ForEach(picks) { photo($0) } }.scrollTargetLayout().padding(.horizontal, 22).padding(
                            .vertical, 14)
                    }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollDisabled(picks.count < 2)
                    if !store.friends.isEmpty, picks.contains(where: { !$0.faces.isEmpty }) {
                        Text(guesses.isEmpty ? "tap a face to say who it is" : "is that right? tap to say").font(.pen(29)).foregroundStyle(
                            Color.pencil
                        ).padding(.horizontal, 24)
                    }
                    TextField(
                        "", text: $text, prompt: Text("say something, or don’t").foregroundStyle(Color.soft.opacity(0.8)), axis: .vertical
                    ).font(.pen(40)).lineLimit(1...6).focused($writing).padding(.horizontal, 24).padding(.top, 14)
                        .onChange(of: text) { _, v in if v.count > 600 { text = String(v.prefix(600)) } }
                    Rectangle().fill(Color.ink.opacity(0.35)).frame(height: 1).padding(.horizontal, 24).padding(.top, 4)
                    if !store.friends.isEmpty { people }
                    Color.clear.frame(height: 110)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).onPaper()
        } glass: {
            Button {
                post()
            } label: {
                // Made-up friends don't count.
                let real = store.friends.filter { !$0.isExample }
                Text(real.isEmpty ? "Post it" : "Post to \(real.count == 1 ? real[0].name : "\(real.count) friends")").font(.fig(18))
                    .foregroundStyle(Color.card).frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.glassProminent).tint(.flashRed).disabled(sent || picks.isEmpty).padding(.horizontal, 22).padding(.bottom, 10)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .toolbar(.hidden, for: .tabBar).feel(.send, sent)
        .task(id: picks) {
            let g = await store.guesses(picks); withAnimation(.settle) { guesses = g }
        }
        .confirmationDialog(
            "Who’s this?", isPresented: Binding(get: { tapped != nil }, set: { if !$0 { tapped = nil } }), titleVisibility: .visible,
            presenting: tapped
        ) { s in
            let guess = named[s.id] == nil ? guesses[s.id] : nil
            ForEach([guess].compactMap { $0 } + store.friends.filter { $0.id != guess?.id }.prefix(12)) { f in
                Button(f == guess ? "Yes, it’s \(f.name)" : f.name) {
                    withAnimation {
                        named[s.id] = f; if !with.contains(where: { $0.id == f.id }) { with.append(f) }
                    }
                }
            }
            if named[s.id] != nil {
                Button("Take the name off", role: .destructive) {
                    withAnimation {
                        if let f = named.removeValue(forKey: s.id), !named.values.contains(where: { $0.id == f.id }) {
                            with.removeAll { $0.id == f.id }
                        }
                    }
                }
            }
        } message: { _ in
            Text("They’re asked first.")
        }
    }
    private func photo(_ p: Pick) -> some View {
        let w = screen.size.width - (router.picks.count > 1 ? 84 : 44), k = min(1.3, max(0.7, p.image.size.height / p.image.size.width)),
            h = (w - 20) * k
        return VStack(spacing: 0) {
            Image(uiImage: p.image).resizable().scaledToFill().frame(width: w - 20, height: h).clipped().overlay {
                // Only when the whole photo is showing do the faces land in the right place.
                if abs(k - p.image.size.height / p.image.size.width) < 0.01, !store.friends.isEmpty {
                    ForEach(Array(p.faces.enumerated()), id: \.offset) { i, r in
                        let id = "\(p.id)-\(i)", f = named[id], maybe = guesses[id]
                        Button {
                            writing = false; tapped = Spot(id: id)
                        } label: {
                            Ring().stroke(Color.card.opacity(f == nil ? 0.9 : 0), style: .init(lineWidth: 2, dash: [5, 5])).overlay {
                                GreaseRing(on: f != nil, width: 4)
                            }.overlay(alignment: .bottom) {
                                if let n = f?.name ?? maybe.map({ $0.name + "?" }) {
                                    Text(n).font(.pen(28)).foregroundStyle(Color.card).fixedSize().shadow(color: .black, radius: 3)
                                        .offset(y: 30)
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(Dips()).frame(width: max(44, r.width * (w - 20) * 1.35), height: max(44, r.height * h * 1.35))
                            .position(x: r.midX * (w - 20), y: r.midY * h).accessibilityLabel(
                                f?.name ?? maybe.map { "Is this \($0.name)?" } ?? "Somebody. Tap to say who.")
                    }
                }
            }
            HStack {
                if p.taken { TakenMark() }; Spacer()
            }.padding(.horizontal, 4).frame(height: 46)
        }.padding([.horizontal, .top], 10).background { Stock(.card).shadow(color: .ink.opacity(0.28), radius: 12, y: 8) }
    }
    private var people: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Who’s in it?").font(.fig(26)).tracking(-0.6)
            Sideways {
                HStack(spacing: 16) {
                    ForEach(store.likely(with: with)) { f in
                        let on = with.contains { $0.id == f.id }
                        Button {
                            withAnimation(.settle) {
                                if on {
                                    with.removeAll { $0.id == f.id }; named = named.filter { $0.value.id != f.id }
                                } else {
                                    with.append(f)
                                }
                            }
                        } label: {
                            VStack(spacing: 7) {
                                FaceStamp(friend: f, size: 58).overlay { GreaseRing(on: on, width: 4).padding(-3) };
                                Text(f.name).font(.fig(14)).lineLimit(1)
                            }.frame(width: 74)
                        }.buttonStyle(Dips()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }.padding(.horizontal, 24).padding(.vertical, 5)
            }.scrollIndicators(.hidden).padding(.horizontal, -24)
            Text(
                with.isEmpty
                    ? "Naming is optional."
                    : "\(with.map(\.name).formatted(.list(type: .and))) will be asked. Until then, nobody else sees the name. They can also take the photo down."
            ).font(.fig(16, .regular)).foregroundStyle(Color.soft)
        }.padding(.horizontal, 24).padding(.top, 30)
    }
    private func post() {
        sent = true; writing = false; let images = router.picks.map { ($0.image, $0.taken) }
        Task { @MainActor in
            let ready = await Task.detached(priority: .userInitiated) { Negative.pack(images) }.value
            guard store.share(packed: ready, text: text, with: with) != nil else { sent = false; Feel.play(.no); return }
            router.composed += 1; router.picks = []; router.home(.issue); router.paths[.make] = []
        }
    }
}

/// On photos that came straight from the camera in this app, so everybody knows nothing was swapped in.
struct TakenMark: View {
    var ink = Color.pencil
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "camera.fill").font(.system(size: 11)); Text("Taken in Papped").font(.fig(13))
        }.foregroundStyle(ink).padding(.horizontal, 9).frame(height: 25).overlay(Capsule().stroke(ink, lineWidth: 1.2)).rotationEffect(
            .degrees(-1.5)
        ).fixedSize()
    }
}

/// Posts on a profile, three across.
struct PostGrid: View {
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let posts: [Pap]
    var body: some View {
        let w = (screen.size.width - 6) / 3
        VStack(alignment: .leading, spacing: 16) {
            Text("Posts").font(.fig(32)).tracking(-0.7).padding(.horizontal, 22)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 3), count: 3), spacing: 3) {
                ForEach(posts) { p in
                    Button {
                        router.go(.pap(p))
                    } label: {
                        Photo(print: p.pic.print()).frame(width: w, height: w * 1.25).overlay(alignment: .topTrailing) {
                            if p.files.count > 1 {
                                Image(systemName: "square.fill.on.square.fill").font(.system(size: 13)).foregroundStyle(.white).shadow(
                                    radius: 3
                                ).padding(8)
                            }
                        }
                    }.buttonStyle(Dips()).zoomFrom("pap-" + p.id.uuidString).accessibilityLabel(
                        p.text?.isEmpty == false ? p.text! : "Photo")
                }
            }.padding(.horizontal, 0)
        }
    }
}
