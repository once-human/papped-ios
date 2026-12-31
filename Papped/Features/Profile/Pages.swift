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
                    Text("drag the loupe, tap a frame").font(.pen(30)).foregroundStyle(Color.pencil).padding(.horizontal, 20).padding(
                        .vertical, 12
                    ).expose(0.15)
                    ContactSheet(prints: p, width: screen.size.width) { router.go(.photo($0)) }.expose(0.1)
                    Color.clear.frame(height: 60)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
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
    @State private var share: Image?
    @State private var asking = false
    @State private var reporting = false
    @State private var note = ""
    /// The front of your profile has to have a face in it.
    @State private var hasFace = false
    @FocusState private var writing: Bool

    var body: some View {
        let w = screen.size.width - 52, h = w * 1.2725
        Page {
            ZStack {
                Color.paper
                ZStack {
                    PrintCard(print: print, height: h, pen: 36).overlay {
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.32), .clear], startPoint: .init(x: -0.4 + tilt.width / 220, y: 0),
                            endPoint: .init(x: 0.7 + tilt.width / 220, y: 1)
                        ).opacity(min(1, abs(tilt.width) / 60)).allowsHitTesting(false)
                    }.opacity(flipped ? 0 : 1)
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
                    .rotation3DEffect(.degrees(180), axis: (0, 1, 0)).opacity(flipped ? 1 : 0).allowsHitTesting(flipped)
                }
                .frame(width: w).rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (0, 1, 0), perspective: 0.45)
                .rotation3DEffect(.degrees(tilt.width / 14), axis: (0, 1, 0), perspective: 0.5).rotation3DEffect(
                    .degrees(-tilt.height / 18), axis: (1, 0, 0), perspective: 0.5
                )
                .gesture(
                    DragGesture().onChanged {
                        tilt = CGSize(width: max(-150, min(150, $0.translation.width)), height: max(-150, min(150, $0.translation.height)))
                    }.onEnded { _ in withAnimation(.settle) { tilt = .zero } }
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
                if let share {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: share, preview: SharePreview(print.caption, image: share)) {
                            Image(systemName: "square.and.arrow.up")
                        }.accessibilityLabel("Send it")
                    }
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
        .task {
            guard print.shot != nil else { return }
            try? await Task.sleep(for: .milliseconds(600))
            let r = ImageRenderer(
                content: PrintCard(print: print, height: 445, pen: 34).frame(width: 370).padding(26).background(Color.paper).overlay {
                    Paper()
                }.environment(store));
            r.scale = 3
            if let i = r.uiImage { withAnimation(.easeInOut) { share = Image(uiImage: i) } }
        }
    }
    private func flip() { writing = false; withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.8)) { flipped.toggle() } }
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
    /// The photo from their face check, so you always know who you're looking at.
    var live: UUID?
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
                        Text(line).font(.fig(44)).tracking(-1.6).lineSpacing(-6);
                        Text(sub).font(.fig(17)).lineLimit(1).minimumScaleFactor(0.7)
                        if let flip {
                            Text(
                                flip.live
                                    ? "Filmed live"
                                        + (faced.map { ", " + $0.formatted(.dateTime.month(.abbreviated).year(.twoDigits)) } ?? "")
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
                        }.buttonStyle(Pop()).allowsHitTesting(edit != nil).accessibilityLabel("Edit your picture")
                    } else if let live {
                        VStack(spacing: 0) {
                            Photo(print: Print(id: live.uuidString, file: live, focus: .init(x: 0.5, y: 0.35))).frame(width: 74, height: 92)
                            Text("live\(faced.map { ", " + $0.formatted(.dateTime.month(.abbreviated).year(.twoDigits)) } ?? "")").font(
                                .pen(19)
                            ).foregroundStyle(Color.ink).frame(height: 25)
                        }.padding([.horizontal, .top], 5).background(Color.card).shadow(color: .black.opacity(0.35), radius: 6, y: 4)
                            .rotationEffect(.degrees(3)).accessibilityElement().accessibilityLabel("Live photo from their face check")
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
        }.frame(width: screen.size.width, height: screen.size.height).clipped()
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
/// Caught is photos of them. Shot is photos by them.
struct Prints: View {
    @Environment(Router.self) private var router
    let caught: [Print]
    let shot: [Print]
    let none: (String, String)
    @State private var second = false
    var body: some View {
        let list = second ? shot : caught
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 28) {
                tab("Caught", false); tab("Shot", true)
            }.padding(.horizontal, 22).padding(.bottom, 26)
            if list.isEmpty { Text(second ? none.1 : none.0).font(.pen(36)).padding(.horizontal, 22) }
            LazyVGrid(columns: [.init(spacing: 16), .init()], spacing: 26) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                    Button {
                        router.go(.photo(p))
                    } label: {
                        PrintCard(print: p, height: 176, pen: 26).rotationEffect(.degrees(i % 2 == 0 ? -1.3 : 1.2))
                    }.buttonStyle(.plain).zoomFrom(p.id).transition(.opacity)
                }
            }.padding(.horizontal, 20)
        }
    }
    private func tab(_ t: String, _ v: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.4)) { second = v }
        } label: {
            Text(t).font(.fig(32)).tracking(-0.7).foregroundStyle(second == v ? Color.ink : Color.soft).padding(.bottom, 10).overlay(
                alignment: .bottom
            ) {
                Scribble().trim(from: 0, to: second == v ? 1 : 0).stroke(Color.flashRed, style: .init(lineWidth: 3.5, lineCap: .round))
                    .frame(height: 7)
            }
        }.buttonStyle(.plain).accessibilityAddTraits(second == v ? .isSelected : [])
    }
}

/// Your profile.
struct YouScreen: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var someone = false
    @State private var share: Image?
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
            sub: store.data.username.map { "@\($0)" } ?? t?.date.spoken.capitalizedFirst ?? "Yet.", live: store.data.portrait,
            faced: store.data.faced, face: .me, papped: store.pappedBy, caught: store.caught, edit: edit)
    }
    private var unfinished: some View {
        let lost = online.me?.lost == true, face = store.data.username != nil && online.me?.phone != false
        return Button {
            if face { router.checking = true } else { router.joining = true }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(lost ? "Your number was used\non another phone" : face ? "Show it's really you" : "Finish joining").font(.fig(26))
                        .tracking(-0.7)
                    Text(
                        lost
                            ? "If that wasn't you, take it back now."
                            : face ? "Fifteen seconds with the front camera." : "Pick a username so friends can find you."
                    ).font(.fig(16, .regular))
                }.multilineTextAlignment(.leading)
                Spacer(); Image(systemName: "chevron.right")
            }.foregroundStyle(Color.ink).padding(22).background(Color.envelope).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        Page {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover(edit: { router.go(.picture) })
                            .overlay(alignment: .bottom) {
                                Menu {
                                    ForEach(store.names, id: \.self) { n in Button(n) { router.open(.camera(n)) } };
                                    Button("Someone else", systemImage: "plus") { someone = true }
                                } label: {
                                    Text("Let someone catch you").font(.fig(18)).foregroundStyle(Color.ink).frame(
                                        maxWidth: .infinity, minHeight: 54
                                    ).background(Color.card, in: Capsule())
                                }.buttonStyle(.plain).padding(.horizontal, 20).padding(.bottom, 112)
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
                        }.buttonStyle(.plain).padding(.bottom, 44)
                        if !store.own.isEmpty { PostGrid(posts: store.own).padding(.bottom, 50) }
                        if !store.mine.isEmpty {
                            Text("Articles").font(.fig(32)).tracking(-0.7).padding(.horizontal, 22).padding(.bottom, 18)
                            Shelf(issues: store.mine).padding(.bottom, 50)
                        }
                        Prints(
                            caught: store.ofMe.map(store.print) + store.withMe.map { $0.pic.print() }, shot: store.printed.map(store.print),
                            none: ("Nobody has caught you yet.", "You haven't printed anyone yet."))
                        Color.clear.frame(height: 80)
                    }.foregroundStyle(Color.ink)
                }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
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
            if let share {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: share, preview: SharePreview(store.data.name, image: share)) {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Send your profile")
                }
            };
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
        .task(id: "\(store.top?.id.uuidString ?? "")\(store.data.name)\(store.data.cover?.uuidString ?? "")") {
            share = nil; guard store.top != nil else { return }; try? await Task.sleep(for: .milliseconds(900));
            share = Darkcloth.image(cover(), store: store, screen: screen)
        }
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { _, p in
            guard let p else { return }; picked = nil
            Task { @MainActor in
                guard let d = try? await p.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                    trouble = "That photo didn't open."; return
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
        .alert("Who's holding the phone?", isPresented: $someone) {
            TextField("Their name", text: $text);
            Button("They're ready") {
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

/// Everything here does something. If a switch can't work yet, it isn't shown.
/// Changes your picture. Friends get the new one when you leave.
struct PictureScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var was: Flip?
    var body: some View {
        Page {
            ScrollView {
                VStack(spacing: 0) {
                    Text("Your picture").font(.fig(46)).tracking(-1.9).foregroundStyle(Color.ink).padding(.top, 16).padding(.bottom, 62)
                    PictureEditor()
                    Text("Friends see this next to your name. People who aren't friends yet see the photo from your face check.").font(
                        .fig(16, .regular)
                    )
                    .foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(30)
                }.frame(maxWidth: .infinity)
            }.scrollIndicators(.hidden).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
        .onAppear { was = store.data.flip }
        .onDisappear { if was != store.data.flip { store.announce(faces: true) } }
    }
}

struct SettingsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var name = ""
    @State private var asking = false
    @State private var size = ""
    @State private var leaving = false
    @State private var trouble: String?
    @State private var username = ""
    @Environment(Online.self) private var online
    var body: some View {
        Form {
            you; camera; people; rest
        }.disabled(leaving)
            .alert(trouble ?? "", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) { Button("OK") {} }
            .font(.fig(17)).scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()).navigationTitle("Settings").tint(
                .flashRed
            )
            .onAppear {
                name = store.data.name; username = store.data.username ?? ""; size = store.size
            }.onDisappear(perform: rename)
            .confirmationDialog(
                "This deletes your account, photos, chats and friends, here and online, and the key in your iCloud Keychain. It can't be undone.",
                isPresented: $asking,
                titleVisibility: .visible
            ) {
                Button("Delete everything", role: .destructive) {
                    leaving = true
                    Task { @MainActor in
                        defer { leaving = false }
                        if online.exists, store.data.phoned == true {
                            do { try await online.leave() } catch { trouble = Trouble.words(error); online.start(); return }
                        }
                        withAnimation(.easeInOut(duration: 0.6)) {
                            router.paths = [:]; router.tab = .issue; store.startOver()
                        }
                    }
                }
            }
    }
    @ViewBuilder private var you: some View {
        Section {
            HStack(spacing: 14) {
                Button {
                    router.go(.picture)
                } label: {
                    FaceStamp(.me, size: 66)
                }.buttonStyle(.plain).accessibilityLabel("Change your picture")
                TextField("Your name", text: $name).font(.fig(26)).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(
                    .done
                ).onSubmit(rename)
            }.padding(.vertical, 4)
        } footer: {
            Text("The name and picture your friends see. Tap the picture to change it.")
        }
        Section {
            LabeledContent("Username") {
                TextField("none yet", text: $username).multilineTextAlignment(.trailing).textInputAutocapitalization(.never)
                    .autocorrectionDisabled().submitLabel(.done)
                    .onChange(of: username) { _, v in
                        let c = SignUp.clean(v); if c != v { username = c }
                    }.onSubmit(claimName)
            }
            Button {
                router.checking = true
            } label: {
                LabeledContent("Face check") { Text(store.data.faced.map { $0.formatted(.dateTime.day().month().year()) } ?? "Do it now") }
            }.foregroundStyle(Color.ink)
            Button {
                router.joining = true
            } label: {
                LabeledContent(
                    "Phone number", value: store.data.phoned == true ? "Proven" : online.exists ? "Prove it" : "Not switched on yet")
            }.foregroundStyle(Color.ink).disabled(!online.exists || store.data.phoned == true)
        }
    }
    @ViewBuilder private var camera: some View {
        Section("Camera") {
            Toggle("Use the darkroom", isOn: Binding(get: { store.data.quick != true }, set: { store.data.quick = !$0 }))
            Toggle("Save copies to Photos", isOn: flag(\.copies))
            Toggle("Start in black and white", isOn: flag(\.mono))
            Toggle("Flash", isOn: Binding(get: { store.data.flash ?? true }, set: { store.data.flash = $0 }))
        }
    }
    @ViewBuilder private var people: some View {
        Section {
            Toggle("Friends nearby can find me", isOn: Binding(get: { store.data.hidden != true }, set: { store.data.hidden = !$0 }))
            Toggle("Show friends when I'm in their chat", isOn: Binding(get: { store.data.shy != true }, set: { store.data.shy = !$0 }))
            Toggle("Carry things for friends", isOn: Binding(get: { store.carries }, set: { store.data.carries = $0 }))
            Toggle(
                "Suggest me in friends' photos",
                isOn: Binding(
                    get: { store.data.find == true },
                    set: {
                        store.data.find = $0; store.announce()
                    }))
            Button("How we keep it real") { router.go(.real) }
            NavigationLink("Privacy") { PrivacyScreen() }
        } header: {
            Text("People and privacy")
        } footer: {
            Text(
                "Nearby works with no internet: friends' phones pass things straight to each other. Carrying takes something sealed to somebody you both know. You can't open it. Suggesting means a friend's phone may ask \"Is this \(store.data.name)?\" when you're in their photo. It happens on their phone, and you still say yes before your name goes on."
            )
        }
    }
    @ViewBuilder private var rest: some View {
        if !store.blocked.isEmpty {
            Section("Blocked") {
                ForEach(store.blocked) { f in
                    HStack {
                        FaceStamp(.name(f.name), size: 32); Text(f.name); Spacer(); Button("Unblock") { withAnimation { store.unblock(f) } }
                    }
                }
            }
        }
        Section("Storage") {
            LabeledContent("On this iPhone", value: size)
            LabeledContent("Photos", value: "\(store.data.shots.count)")
            Toggle(
                "Example people",
                isOn: Binding(
                    get: { store.hasCast },
                    set: { on in
                        withAnimation { if on { store.bringCast() } else { store.dropExamples() } };
                        if on { Task { await store.dressCast() } }
                    }))
        }
        Section {
            Button("Delete account and everything", role: .destructive) { asking = true }
        } footer: {
            Text("Papped \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
        }
    }
    private func flag(_ k: WritableKeyPath<Store.Saved, Bool?>) -> Binding<Bool> {
        Binding(get: { store.data[keyPath: k] ?? false }, set: { store.data[keyPath: k] = $0 })
    }
    private func rename() {
        guard store.data.joined, !name.trimmed.isEmpty, name.trimmed != store.data.name else { return }
        store.data.name = String(name.trimmed.prefix(24)); store.announce();
        if online.exists { Task { try? await online.save(name: store.data.name) } }
    }
    private func claimName() {
        guard username.count >= 3, username != store.data.username else { username = store.data.username ?? ""; return }
        guard online.exists else { store.data.username = username; store.announce(); return }
        Task {
            do { try await online.save(username: username); store.announce() } catch {
                trouble = Trouble.words(error); username = store.data.username ?? ""
            }
        }
    }
}

struct PrivacyScreen: View {
    private let all: [(String, String)] = [
        (
            "What only you and your friends can see",
            "Posts, captions, names, comments and chats are locked on your phone and opened on your friends' phones. We pass them along and can't open them. If you report something, that one thing is sent to us so a person can look at it."
        ),
        (
            "What we can see",
            "Your username, name and live photo, because that's how friends find you. Your phone number, scrambled, so one person has one account. How many people have papped you. When your phone connects, and how much it sends."
        ),
        (
            "Your face",
            "The face check runs on this iPhone. It checks that a real person is there, and it doesn't work out who you are. One photo from it goes on your profile, and the short film at the end becomes your moving picture. The rest isn't kept. When you change your picture, your phone checks it's still you. If you switch on suggestions, your friends' phones may ask \"Is this them?\" about their own photos. That happens on their phones, and we never get it. We keep no map of anyone's face, and nobody can search for you with a photo."
        ),
        (
            "Camera and gallery",
            "The camera is for photos, the face check and your moving picture. If you allow it, Papped shows your whole gallery so choosing is easier. Looking happens on your phone, and only photos you post or send leave it."
        ),
        (
            "Your name on photos",
            "Nobody can put your name on a photo unless you say yes. Until you do, only the two of you know you were asked."
        ),
        (
            "How long things are kept",
            "Chats stay online, locked, for 30 days after they arrive, so a new iPhone can catch up. They stay on your phones until you clear them, and unsending takes a message off both phones. Posts stay until you delete them."
        ),
        (
            "If you lose your iPhone",
            "Your key is in your own iCloud Keychain, and we never have it. Sign in to your Apple Account on a new iPhone and Papped comes back. Film you haven't developed doesn't. If you lose the key as well, nobody can open what it locked, us included."
        ),
        (
            "Deleting",
            "Deleting a post removes it from your friends' phones the next time they open Papped. Deleting your account removes everything of yours online straight away. Somebody could still have taken a screenshot."
        ),
        ("Ads and tracking", "None."),
    ]
    var body: some View {
        Form { ForEach(all, id: \.0) { t, s in Section(t) { Text(s) } } }.font(.fig(17)).scrollContentBackground(.hidden).background(
            Color.paper.ignoresSafeArea()
        ).navigationTitle("Privacy")
    }
}
