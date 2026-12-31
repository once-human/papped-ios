import PhotosUI
import SwiftUI

/// Every frame of a roll, with the loupe.
struct SheetScreen: View {
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let title: String
    let pics: [Pic]
    var body: some View {
        let p = pics.enumerated().map { $1.print($0) }
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title.isEmpty ? "Contact sheet" : title).font(.fig(44)).tracking(-1.4).padding(.top, screen.top + 58).padding(
                        .horizontal, 20
                    ).expose()
                    Text("drag the glass, tap a photo").font(.pen(30)).foregroundStyle(Color.pencil).padding(.horizontal, 20).padding(
                        .vertical, 12
                    ).expose(0.15)
                    ContactSheet(prints: p, width: screen.size.width) { router.go(.photo($0)) }.expose(0.1)
                    Color.clear.frame(height: 60)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).onPaper()
        } glass: {
            EmptyView()
        }
    }
}

/// One print. Tilt it, or turn it over and write on the back.
struct PhotoScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let print: Print
    @State private var flipped = false
    @State private var tilt = CGSize.zero
    @State private var asking = false
    @State private var drag = Feel.Drag()
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var reporting = false
    @State private var note = ""
    /// The front of your profile has to have a face in it.
    @State private var hasFace = false
    @FocusState private var writing: Bool

    var body: some View {
        let w = screen.size.width - 52, h = w * 1.2725
        Page {
            ZStack {
                Stock(.paper)
                Turned(angle: flipped ? 180 : 0) {
                    PrintCard(print: print, height: h, pen: 36).overlay {
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.32), .clear], startPoint: .init(x: -0.4 + tilt.width / 220, y: 0),
                            endPoint: .init(x: 0.7 + tilt.width / 220, y: 1)
                        ).opacity(min(1, abs(tilt.width) / 60)).allowsHitTesting(false)
                    }
                } back: {
                    VStack(alignment: .leading, spacing: 22) {
                        if print.shot != nil {
                            TextField(
                                "", text: $note, prompt: Text("write something on the back").foregroundStyle(Color.soft), axis: .vertical
                            ).font(.pen(42)).focused($writing).lineLimit(1...6)
                            if let d = print.shot?.date { Text(d.spoken).font(.pen(32)).foregroundStyle(Color.soft) }
                        } else {
                            Text(print.caption).font(.pen(46))
                        }
                        if !print.by.isEmpty { Text(print.by).font(.pen(36)).foregroundStyle(Color.pencil) }
                        Spacer()
                    }
                    .padding(30).frame(maxWidth: .infinity, alignment: .leading).frame(height: h + 73).background(
                        Color(red: 0.925, green: 0.898, blue: 0.839)
                    ).shadow(color: .ink.opacity(0.25), radius: 12, y: 8)
                }
                .frame(width: w)
                .rotation3DEffect(.degrees(tilt.width / 14), axis: (0, 1, 0), perspective: 0.5).rotation3DEffect(
                    .degrees(-tilt.height / 18), axis: (1, 0, 0), perspective: 0.5
                )
                .gesture(
                    DragGesture().onChanged {
                        tilt = CGSize(width: max(-150, min(150, $0.translation.width)), height: max(-150, min(150, $0.translation.height)))
                        drag.move(min(0.45, abs($0.velocity.width) / 2200), rough: 0.25)
                    }.onEnded {
                        // Pushed hard enough sideways, it goes over.
                        drag.stop(); if abs($0.predictedEndTranslation.width) > 320 { flip() }; withAnimation(.settle) { tilt = .zero }
                    }
                )
                .onTapGesture(perform: flip).foregroundStyle(Color.ink).offset(y: writing ? -90 : 0).animation(.settle, value: writing)
            }.frame(width: screen.size.width, height: screen.size.height).physical()
        } glass: {
            EmptyView()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(flipped ? "See the photo" : "Read the back", action: flip) }
            if print.shot != nil {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: Later(name: "\(print.caption).jpg", make: poster), preview: SharePreview(print.caption)) {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Send it")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let s = print.shot, !s.ofMe, s.stage == .printed, let u = store.image(s.id) {
                            Button("Post it", systemImage: "square.and.arrow.up.on.square") {
                                router.home(.make);
                                router.picks = [Pick(id: s.id.uuidString, image: u, taken: s.example != true, faces: PostScreen.faces(u))];
                                router.go(.compose)
                            }
                        }
                        if let s = print.shot, s.ofMe {
                            if hasFace { Button("Put it on my profile", systemImage: "person.crop.circle") { store.data.top = s.id } }
                            if s.example != true { Button("Report", systemImage: "flag") { reporting = true } }
                        }; Button("Delete", systemImage: "trash", role: .destructive) { asking = true }
                    } label: {
                        Image(systemName: "ellipsis")
                    }.accessibilityLabel("More")
                }
            }
        }
        .confirmationDialog("Delete this photo for good?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let s = print.shot { router.back(); store.remove(s) } }
        }
        .modifier(
            Reporting(on: $reporting, friend: store.friends.first { $0.name == print.by }, about: print.by, ref: print.id) {
                if let s = print.shot { router.back(); store.remove(s) }
            }
        )
        .task {
            if let s = print.shot, s.ofMe, let u = store.image(s.id) {
                hasFace = await Task.detached { !PostScreen.faces(u).isEmpty }.value
            }
        }
        .onAppear { note = store.data.shots.first { $0.id == print.shot?.id }?.note ?? "" }
        .onChange(of: note) { _, t in if let s = print.shot { store.note(s.id, t) } }
    }
    private func poster() -> URL? {
        Darkcloth.file(
            PrintCard(print: print, height: 445, pen: 34).frame(width: 370).padding(26).background { Stock(.paper) }, print.caption,
            store: store,
            screen: screen)
    }
    private func flip() {
        writing = false; Feel.play(.flip); withAnimation(calm ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.7)) { flipped.toggle() }
    }
}

/// A front and a back. You only ever see one of them: they swap at the exact moment the print is edge on.
struct Turned<A: View, B: View>: View, Animatable {
    var angle: Double
    @ViewBuilder var front: A
    @ViewBuilder var back: B
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }
    var body: some View {
        let over = angle >= 90, edge = sin(angle * .pi / 180)
        ZStack {
            front.opacity(over ? 0 : 1).allowsHitTesting(!over).accessibilityHidden(over)
            back.rotation3DEffect(.degrees(180), axis: (0, 1, 0)).opacity(over ? 1 : 0).allowsHitTesting(over).accessibilityHidden(!over)
        }.rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.45).scaleEffect(1 - 0.07 * edge).rotationEffect(
            .degrees(1.6 * edge))
    }
}

/// One picture, a name in red. Yours and your friends' look the same.
struct ProfileCover: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let title: String
    let photo: Print?
    let line: String
    let sub: String
    var faced: Date?
    var face: FaceStamp.Who?
    var papped: Int?
    var caught: Int?
    /// Only on your own.
    var edit: (() -> Void)?
    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if let photo {
                    Photo(print: photo)
                } else {
                    LinearGradient(colors: [.envelope, Color(red: 0.86, green: 0.55, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                }
            }.modifier(Parallax(on: !still))
            if photo != nil {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.4), location: 0.14),
                        .init(color: .clear, location: 0.34),
                        .init(color: .clear, location: 0.36), .init(color: .black.opacity(0.8), location: 0.8),
                    ], startPoint: .top, endPoint: .bottom)
            }
            Text(title).font(.fig(112, .semibold)).tracking(-7).lineLimit(1).minimumScaleFactor(0.35).foregroundStyle(Color.flashRed).frame(
                maxWidth: .infinity
            ).frame(height: 108).padding(.horizontal, 18).padding(.top, screen.top + 40)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(line).font(.fig(44)).tracking(-1.6).lineHeight(.multiple(factor: 0.98));
                        Text(sub).font(.fig(17)).lineLimit(1).minimumScaleFactor(0.7)
                        if let flip {
                            Text(
                                flip.live
                                    ? "Filmed live" + (faced.map { ". Face checked " + $0.formatted(.dateTime.month(.wide).year()) } ?? "")
                                    : "From a photo"
                            ).font(.pen(24))
                        }
                    }
                    Spacer(minLength: 10)
                    if let face {
                        Button {
                            edit?()
                        } label: {
                            FaceStamp(face, size: 118).overlay(alignment: .bottomTrailing) {
                                if edit != nil {
                                    Label("Edit", systemImage: "pencil").font(.fig(15)).foregroundStyle(Color.ink).padding(.horizontal, 11)
                                        .frame(height: 32)
                                        .background(Color.card, in: Capsule()).shadow(color: .black.opacity(0.3), radius: 3, y: 2).offset(
                                            x: 6, y: 12)
                                }
                            }.rotationEffect(.degrees(2))
                        }.buttonStyle(Pop()).allowsHitTesting(edit != nil).accessibilityLabel(
                            edit != nil ? "Edit your picture" : "Their picture"
                        ).accessibilityRemoveTraits(
                            edit == nil ? .isButton : [])
                    }
                }
                if let papped, let caught {
                    HStack(alignment: .top, spacing: 0) {
                        stat(papped, "Papped by", papped == 1 ? "person" : "people");
                        stat(caught, "Caught", caught == 1 ? "person" : "people")
                    }
                    .overlay(alignment: .top) { Rectangle().frame(height: 1.5).opacity(0.8) }.padding(.top, 12)
                }
            }
            .foregroundStyle(photo == nil ? Color.ink : Color.card).padding(.horizontal, 20).padding(.bottom, 186).frame(
                maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }.frame(width: screen.size.width, height: screen.size.height).clipped().underClock()
    }
    private var flip: Flip? {
        switch face {
        case .me: store.data.flip;
        case .friend(let f): f.flip;
        default: nil
        }
    }
    private func stat(_ n: Int, _ t: String, _ u: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t).font(.fig(17)).padding(.top, 10)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(n)").font(.fig(62)).tracking(-3).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).contentTransition(
                    .numericText());
                Text(u).font(.fig(17))
            }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
/// Photos of somebody, and photos by them.
struct Prints: View {
    @Environment(Router.self) private var router
    let caught: [Print]
    let shot: [Print]
    var names = ("Of me", "By me")
    let none: (String, String)
    @State private var second = false
    var body: some View {
        let list = second ? shot : caught
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 28) {
                tab(names.0, false); tab(names.1, true)
            }.padding(.horizontal, 22).padding(.bottom, 26)
            if list.isEmpty { Text(second ? none.1 : none.0).font(.pen(36)).padding(.horizontal, 22) }
            LazyVGrid(columns: [.init(spacing: 16), .init()], spacing: 26) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                    Button {
                        router.go(.photo(p))
                    } label: {
                        PrintCard(print: p, height: 176, pen: 26).rotationEffect(.degrees(i % 2 == 0 ? -1.3 : 1.2))
                    }.buttonStyle(Dips()).zoomFrom(p.id).transition(.opacity)
                }
            }.padding(.horizontal, 20)
        }
    }
    private func tab(_ t: String, _ v: Bool) -> some View {
        Button {
            guard second != v else { return }; Feel.play(.tick); withAnimation(.snappy(duration: 0.28)) { second = v }
        } label: {
            Text(t).font(.fig(32)).tracking(-0.7).foregroundStyle(second == v ? Color.ink : Color.soft).padding(.bottom, 10).overlay(
                alignment: .bottom
            ) {
                Scribble().trim(from: 0, to: second == v ? 1 : 0).stroke(Color.flashRed, style: .init(lineWidth: 3.5, lineCap: .round))
                    .frame(height: 7)
            }
        }.buttonStyle(Dips()).accessibilityAddTraits(second == v ? .isSelected : [])
    }
}

/// Your profile.
struct YouScreen: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var someone = false
    @State private var text = ""
    @State private var choosing = false
    @State private var shooting = false
    @State private var picked: PhotosPickerItem?
    @State private var trouble: String?
    private func cover(edit: (() -> Void)? = nil) -> ProfileCover {
        let t = store.top, own = store.data.cover.map { Print(id: $0.uuidString, file: $0) }
        return ProfileCover(
            title: store.data.name, photo: own ?? t.map(store.print) ?? store.own.first?.pic.print(),
            line: t.map { "Caught,\nby \($0.by)." } ?? (store.own.isEmpty ? "Nobody has\nthe pictures." : "In your\nown words."),
            sub: store.data.username.map { "@\($0)" } ?? t?.date.spoken.capitalizedFirst ?? "Yet.",
            faced: store.data.faced, face: .me, papped: store.pappedBy, caught: store.caught, edit: edit)
    }
    private var unfinished: some View {
        let lost = online.me?.lost == true, face = store.data.username != nil && online.me?.phone != false
        return Button {
            if face { router.checking = true } else { router.joining = true }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(lost ? "Your number was used\non another phone" : face ? "Show it’s really you" : "Finish joining").font(.fig(26))
                        .tracking(-0.7)
                    Text(
                        lost
                            ? "If that wasn’t you, take it back now."
                            : face ? "Fifteen seconds with the front camera." : "Pick a username so friends can find you."
                    ).font(.fig(16, .regular))
                }.multilineTextAlignment(.leading)
                Spacer(); Image(systemName: "chevron.right")
            }.foregroundStyle(Color.ink).padding(22).background { Stock(.envelope) }.contentShape(Rectangle())
        }.buttonStyle(Dips())
    }
    var body: some View {
        Page {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover(edit: { router.go(.picture) })
                            .overlay(alignment: .bottom) {
                                Menu {
                                    ForEach(Array(store.names.prefix(12)), id: \.self) { n in Button(n) { router.open(.camera(n)) } };
                                    Button("Someone else", systemImage: "plus") { someone = true }
                                } label: {
                                    Text("Let someone catch you").font(.fig(18)).foregroundStyle(Color.ink).frame(
                                        maxWidth: .infinity, minHeight: 54
                                    ).background(Color.card, in: Capsule())
                                }.buttonStyle(Dips()).padding(.horizontal, 20).padding(.bottom, 112)
                            }
                        if store.data.portrait == nil || store.data.username == nil || online.me?.phone == false { unfinished }
                        Color.clear.frame(height: 46).id("numbers")
                        Button {
                            router.go(.stickers)
                        } label: {
                            HStack(spacing: 14) {
                                HStack(spacing: -14) {
                                    ForEach(store.stickers.prefix(3), id: \.self) { FaceStamp(.flip($0), size: 46) }
                                    if store.stickers.isEmpty {
                                        Image(systemName: "scissors").font(.system(size: 24)).frame(width: 46, height: 46)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Stickers").font(.fig(22)).tracking(-0.5)
                                    Text(store.stickers.isEmpty ? "Cut one out of any photo" : "\(store.stickers.count) of your own").font(
                                        .fig(16, .regular)
                                    )
                                    .foregroundStyle(Color.soft)
                                }
                                Spacer(); Image(systemName: "chevron.right").foregroundStyle(Color.soft)
                            }.padding(.horizontal, 22).contentShape(Rectangle())
                        }.buttonStyle(Dips()).padding(.bottom, 44)
                        if !store.own.isEmpty { PostGrid(posts: store.own).padding(.bottom, 50) }
                        if !store.mine.isEmpty {
                            Text("Articles").font(.fig(32)).tracking(-0.7).padding(.horizontal, 22).padding(.bottom, 18)
                            Shelf(issues: store.mine).padding(.bottom, 50)
                        }
                        Prints(
                            caught: store.ofMe.map(store.print) + store.withMe.map { $0.pic.print() }, shot: store.printed.map(store.print),
                            none: ("Nobody has caught you yet.", "You haven’t caught anyone yet."))
                        Color.clear.frame(height: 80)
                    }.foregroundStyle(Color.ink)
                }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).onPaper()
                    .task {
                        if Camera.isTest, Camera.testScreen == "you2" {
                            try? await Task.sleep(for: .milliseconds(500)); proxy.scrollTo("numbers", anchor: .top)
                        }
                    }
            }
        } glass: {
            EmptyView()
        }
        .toolbar {
            if store.top != nil || store.data.cover != nil {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(
                        item: Later(name: "\(store.data.name).jpg") {
                            Darkcloth.file(cover(), store.data.name, store: store, screen: screen)
                        },
                        preview: SharePreview(store.data.name)
                    ) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Send your profile")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Choose a photo", systemImage: "photo") { choosing = true }
                    Button("Take one", systemImage: "camera") { shooting = true }
                    if store.data.cover != nil {
                        Button("Go back to the latest photo of me", systemImage: "arrow.uturn.backward") {
                            withAnimation(.easeInOut) { store.setCover(nil) }
                        }
                    }
                } label: {
                    Image(systemName: "photo.badge.plus")
                }.accessibilityLabel("Change your cover photo")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.go(.settings)
                } label: {
                    Image(systemName: "gearshape")
                }.accessibilityLabel("Settings")
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { _, p in
            guard let p else { return }; picked = nil
            Task { @MainActor in
                guard let d = try? await p.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                    trouble = "That photo didn’t open."; return
                }
                if PostScreen.isMade(d) { trouble = "That one was made by AI, so it stays out."; return }
                withAnimation(.easeInOut) { store.setCover(u) }
            }
        }
        .fullScreenCover(isPresented: $shooting) {
            QuickCamera { u in
                shooting = false; if let u { withAnimation(.easeInOut) { store.setCover(u) } }
            }.ignoresSafeArea()
        }
        .alert(trouble ?? "", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} }
        .alert("Who’s holding the phone?", isPresented: $someone) {
            TextField("Their name", text: $text);
            Button("They’re ready") {
                let n = text.trimmed; text = "";
                if !n.isEmpty { if !store.names.contains(n) { store.data.crew.append(n) }; router.open(.camera(n)) }
            }; Button("Cancel", role: .cancel) { text = "" }
        }
    }
}
extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
struct Scribble: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); p.move(to: .init(x: 0, y: r.midY));
        p.addCurve(
            to: .init(x: r.maxX * 0.94, y: r.midY - 1), control1: .init(x: r.width * 0.3, y: r.maxY + 3),
            control2: .init(x: r.width * 0.55, y: r.minY - 5));
        return p
    }
}

/// Changes your picture. Friends get the new one when you leave.
struct PictureScreen: View {
    @Environment(Online.self) private var online
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var was: Flip?
    var body: some View {
        Page {
            ScrollView {
                VStack(spacing: 0) {
                    Text("Your picture").font(.fig(46)).tracking(-1.9).foregroundStyle(Color.ink).padding(.top, 4).padding(.bottom, 48)
                    PictureEditor()
                    Text(
                        store.data.strangers == true
                            ? "Everyone sees this. You can change that in Settings." : "Friends see this. Everyone else sees your letter."
                    ).font(
                        .fig(16, .regular)
                    )
                    .foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.vertical, 18)
                }.frame(maxWidth: .infinity)
            }.scrollIndicators(.hidden).onPaper()
        } glass: {
            EmptyView()
        }
        .onAppear { was = store.data.flip }
        .onDisappear {
            if was != store.data.flip {
                store.announce(faces: true);
                if store.data.strangers == true { Task { try? await online.sendPicture(MenuFace.still(store)) } }
            }
        }
    }
}
