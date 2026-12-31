import Photos
import SwiftUI

/// Everything here does something. If a switch can't work yet, it isn't shown.
struct SettingsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        SetPage("Settings") {
            Button {
                router.go(.picture)
            } label: {
                HStack(spacing: 16) {
                    FaceStamp(.me, size: 84)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.data.name).font(.fig(32)).tracking(-1).lineLimit(1).minimumScaleFactor(0.6)
                        Text(store.data.username.map { "@\($0)" } ?? "No username yet").font(.fig(17, .regular)).foregroundStyle(Color.soft)
                    }
                    Spacer(minLength: 0)
                }.padding(18).background { Stock(.card).shadow(color: .ink.opacity(0.18), radius: 7, y: 4) }.rotationEffect(.degrees(-0.7))
                    .contentShape(Rectangle())
            }.buttonStyle(Pop(by: 1.02)).padding(.bottom, 18)
            SetLink("You", "Name, username, number, face check") { SetYou() }
            SetLink("Who sees what", store.data.strangers == true ? "Strangers see your picture" : "Strangers see your letter") { SetWho() }
            SetLink("Home", store.data.newest == true ? "Newest first" : "Closest people first") { SetHome() }
            SetLink("Look", ["Plain", "Soft paper", "Full paper"][store.data.paper ?? 2]) { SetLook() }
            SetLink("Feel", (store.data.feel ?? 12) == 0 ? "Off" : "How it clicks, knocks and winds") { SetFeel() }
            SetLink("Camera", store.data.dark == true ? "Develops in the darkroom" : "Ready as you take them") { SetCamera() }
            SetLink("Chats", "\(store.data.chats?.count ?? 0) on this iPhone") { SetChats() }
            SetLink("Storage", store.size) { SetStorage() }
            if !store.blocked.isEmpty { SetLink("Blocked", "\(store.blocked.count)") { SetBlocked() } }
            SetLink("Privacy", "What we can see, and what we can’t") { PrivacyScreen() }
            SetGo("How we keep it real") { router.go(.real) }
            SetLink("Leave", "Delete your account") { SetLeave() }
            Text("Papped \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").font(.pen(26)).foregroundStyle(
                Color.pencil
            ).padding(.top, 26)
        }
    }
}

// MARK: Pieces
/// A page of settings, on the same paper as everything else.
struct SetPage<C: View>: View {
    @Environment(\.screen) private var screen
    let title: String
    @ViewBuilder var content: C
    init(_ t: String, @ViewBuilder _ c: () -> C) { title = t; content = c() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.fig(62)).tracking(-3).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 4).padding(.bottom, 20)
                content
            }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.bottom, 130)
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).onPaper().tint(.flashRed).navigationBarTitleDisplayMode(.inline)
    }
}
private struct SetLine<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        content.frame(minHeight: 62).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).overlay(alignment: .bottom) {
            Rectangle().fill(Color.ink.opacity(0.13)).frame(height: 1)
        }
    }
}
private struct SetWords: View {
    let t: String, s: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.fig(20))
            if let s, !s.isEmpty {
                Text(s).font(.fig(15, .regular)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            }
        }.multilineTextAlignment(.leading).padding(.vertical, 11)
    }
}
struct SetLink<D: View>: View {
    let t: String, s: String
    @ViewBuilder var to: D
    init(_ t: String, _ s: String, @ViewBuilder _ d: () -> D) { self.t = t; self.s = s; to = d() }
    var body: some View {
        NavigationLink {
            to
        } label: {
            SetLine {
                HStack {
                    SetWords(t: t, s: s); Spacer(minLength: 8);
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.soft)
                }
            }
        }.buttonStyle(Pop(by: 0.985))
    }
}
private struct SetGo: View {
    let t: String, s: String?, red: Bool, go: () -> Void
    init(_ t: String, _ s: String? = nil, red: Bool = false, _ go: @escaping () -> Void) {
        self.t = t; self.s = s; self.red = red; self.go = go
    }
    var body: some View {
        Button(action: go) { SetLine { SetWords(t: t, s: s) } }.buttonStyle(Pop(by: 0.985)).foregroundStyle(red ? Color.pencil : .ink)
    }
}
private struct SetSwitch: View {
    let t: String, s: String?
    @Binding var on: Bool
    init(_ t: String, _ s: String? = nil, _ on: Binding<Bool>) { self.t = t; self.s = s; _on = on }
    var body: some View { SetLine { Toggle(isOn: $on) { SetWords(t: t, s: s) } }.feel(on, on: .snap, off: .tick) }
}
private struct SetNote: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View {
        Text(t).font(.fig(15, .regular)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.vertical, 14)
    }
}
private struct SetHead: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.pen(32)).foregroundStyle(Color.pencil).padding(.top, 26) }
}
extension Store {
    /// A switch for something that's off, or on, until you touch it.
    fileprivate func flag(_ k: WritableKeyPath<Saved, Bool?>, not: Bool = false) -> Binding<Bool> {
        Binding(get: { (self.data[keyPath: k] ?? false) != not }, set: { self.data[keyPath: k] = $0 != not })
    }
}

// MARK: Pages
private struct SetYou: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Online.self) private var online
    @State private var name = ""
    @State private var username = ""
    @State private var trouble: String?
    var body: some View {
        SetPage("You") {
            SetLine {
                LabeledContent("Name") {
                    TextField("Your name", text: $name).multilineTextAlignment(.trailing).textInputAutocapitalization(.words)
                        .autocorrectionDisabled().submitLabel(.done).onSubmit(rename)
                }
            }
            SetLine {
                LabeledContent("Username") {
                    TextField("none yet", text: $username).multilineTextAlignment(.trailing).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().submitLabel(.done).onChange(of: username) { _, v in
                            let c = SignUp.clean(v); if c != v { username = c }
                        }.onSubmit(claim)
                }
            }
            if let trouble { Text(trouble).font(.fig(16)).foregroundStyle(Color.pencil).padding(.top, 10) }
            SetGo("Your picture", "Film one, use a photo, change the background") { router.go(.picture) }
            SetGo(
                "Face check",
                store.data.faced.map { "Done \($0.formatted(.dateTime.day().month(.wide).year())). Only this iPhone has the photo." }
                    ?? "Fifteen seconds. Only this iPhone keeps the photo."
            ) { router.checking = true }
            SetGo(
                "Phone number",
                store.data.phoned == true
                    ? "Proven. Nobody on Papped sees it." : online.exists ? "Prove it’s yours" : "Not switched on in this version"
            ) { router.joining = true }
            .disabled(!online.exists || store.data.phoned == true)
        }.font(.fig(20)).onAppear {
            name = store.data.name; username = store.data.username ?? ""
        }.onDisappear {
            rename(); if username.count >= 3, username != store.data.username { claim() }
        }
    }
    private func rename() {
        guard store.data.joined, !name.trimmed.isEmpty, name.trimmed != store.data.name else { return }
        store.rename(name); store.announce(); Feel.play(.done)
        if online.exists { Task { try? await online.save(name: store.data.name) } }
    }
    private func claim() {
        guard username.count >= 3, username != store.data.username else { username = store.data.username ?? ""; return }
        guard online.exists else { store.data.username = username; store.announce(); Feel.play(.done); return }
        Task {
            do { try await online.save(username: username); store.announce(); Feel.play(.done) } catch {
                trouble = Trouble.words(error); username = store.data.username ?? ""; Feel.play(.no)
            }
        }
    }
}
private struct SetWho: View {
    @Environment(Store.self) private var store
    @Environment(Online.self) private var online
    var body: some View {
        SetPage("Who sees what") {
            SetHead("people you don’t know")
            SetSwitch(
                "Show them my picture", "Off, they see the first letter of your name. Your face check photo is never shown to anyone.",
                store.flag(\.strangers)
            )
            .onChange(of: store.data.strangers) { _, _ in Task { try? await online.sendPicture(MenuFace.still(store)) } }
            SetHead("people near you")
            SetSwitch(
                "Show my name to phones nearby",
                "Anyone near you with Papped open can see it and ask to be friends. Off, only your friends’ phones know it’s you.",
                Binding(get: { store.data.hidden == false }, set: { store.data.hidden = !$0 }))
            SetHead("your friends")
            SetSwitch(
                "Show when I’m in their chat", "And when you’re writing.",
                Binding(get: { store.data.shy == false }, set: { store.data.shy = !$0 }))
            SetSwitch(
                "Carry things for friends", "You pass on something sealed to somebody you both know. You can’t open it.",
                Binding(get: { store.carries }, set: { store.data.carries = $0 }))
            SetHead("your name on photos")
            SetSwitch(
                "Friends can ask to add it", "Nobody can put it on without your yes. Off, they’re told no straight away.",
                store.flag(\.noTags, not: true))
            SetSwitch(
                "Suggest me to friends",
                "A friend’s phone may ask \"Is this \(store.data.name)?\" when you’re in their photo. It happens on their phone.",
                Binding(
                    get: { store.data.find == true },
                    set: {
                        store.data.find = $0; store.announce()
                    }))
        }
    }
}
private struct SetHome: View {
    @Environment(Store.self) private var store
    var body: some View {
        SetPage("Home") {
            SetHead("which photos come first")
            Picking(
                options: ["Closest people", "Newest"],
                on: Binding(get: { store.data.newest == true ? 1 : 0 }, set: { store.data.newest = $0 == 1 })
            ).padding(.vertical, 12)
            SetNote("Closest people means who you chat with, post with and react to. Your phone works it out, and nobody else can see it.")
            SetSwitch("Show Right now", "Friends’ notes, under the first photo.", store.flag(\.noNow, not: true))
            SetHead("nights")
            SetSwitch(
                "Find my nights out", "Your phone picks the good photos from your gallery. Nothing leaves it.",
                store.flag(\.noNights, not: true))
        }
    }
}
private struct SetLook: View {
    @Environment(Store.self) private var store
    var body: some View {
        SetPage("Look") {
            HStack(spacing: 14) {
                PrintCard(print: Print(id: "look", asset: "shore", caption: "like this"), height: 168, pen: 26).frame(width: 150)
                    .rotationEffect(.degrees(-3))
                Text("Aa").font(.fig(70)).tracking(-3).frame(maxWidth: .infinity).frame(height: 150).background { Stock(.envelope) }
                    .rotationEffect(.degrees(2))
            }.padding(.vertical, 14)
            SetHead("the paper")
            Picking(
                options: ["None", "Soft", "Full"],
                on: Binding(get: { store.data.paper ?? 2 }, set: { v in withAnimation(.easeInOut) { store.data.paper = v } })
            ).padding(.vertical, 12)
            SetSwitch("Paper on photos too", "Off, photos look exactly the way they were taken.", store.flag(\.printed))
            SetHead("moving pictures")
            SetSwitch("Always playing", "Off, faces and moving stickers stay still.", store.flag(\.stillFaces, not: true))
        }
    }
}
private struct SetFeel: View {
    @Environment(Store.self) private var store
    @State private var hit: Feel.Kind?
    var body: some View {
        SetPage("Feel") {
            Text("Turn it until it feels right.").font(.fig(18, .regular)).foregroundStyle(Color.soft)
            Ruler(value: Binding(get: { store.data.feel ?? 12 }, set: { store.data.feel = $0 })).padding(.top, 10).padding(.horizontal, -22)
            SetSwitch("While scrolling", "The grain of the paper going by, and a knock at the end.", store.flag(\.quietScroll, not: true))
            SetHead("press one")
            LazyVGrid(columns: [.init(spacing: 12), .init()], spacing: 12) {
                ForEach(Feel.Kind.allCases, id: \.self) { k in
                    Button {
                        Feel.play(k); hit = k
                    } label: {
                        Text(k.words).font(.fig(17)).frame(maxWidth: .infinity, minHeight: 62).background {
                            Stock(hit == k ? .envelope : .card)
                        }.shadow(color: .ink.opacity(0.16), radius: 3, y: 2)
                    }.buttonStyle(Quiet())
                }
            }.padding(.top, 12)
        }
    }
    /// Moves, but leaves the feeling to what it's showing.
    private struct Quiet: ButtonStyle {
        func makeBody(configuration c: Configuration) -> some View {
            c.label.scaleEffect(c.isPressed ? 0.95 : 1).animation(.spring(duration: 0.2, bounce: 0.5), value: c.isPressed)
        }
    }
}
/// A ruler you pull under a red needle. Every mark clicks at the strength it stands for.
struct Ruler: View {
    @Environment(\.screen) private var screen
    @Binding var value: Int
    @State private var at: Int?
    var body: some View {
        VStack(spacing: 0) {
            Text(value == 0 ? "Off" : "\(value)").font(.fig(58)).tracking(-2.4).monospacedDigit().contentTransition(
                .numericText(value: Double(value))
            ).animation(.snappy(duration: 0.2), value: value)
            ZStack {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(0...20, id: \.self) { i in
                            Capsule().fill(Color.ink.opacity(i % 5 == 0 ? 0.9 : 0.4)).frame(
                                width: i % 5 == 0 ? 3 : 2, height: i % 5 == 0 ? 42 : 24
                            ).frame(width: 18, height: 64)
                        }
                    }.scrollTargetLayout()
                }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollPosition(id: $at, anchor: .center).contentMargins(
                    .horizontal, screen.size.width / 2 - 9, for: .scrollContent
                )
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0), .init(color: .black, location: 0.25), .init(color: .black, location: 0.75),
                            .init(color: .clear, location: 1),
                        ], startPoint: .leading, endPoint: .trailing)
                }
                Capsule().fill(Color.flashRed).frame(width: 4, height: 62).allowsHitTesting(false)
            }.frame(height: 64)
        }.onAppear { at = value }.onChange(of: at) { _, v in
            guard let v, v != value else { return }; value = v; Feel.strength = Swift.Float(v) / 12; Feel.play(v % 5 == 0 ? .snap : .tick)
        }.accessibilityElement().accessibilityLabel("Strength").accessibilityValue("\(value) of 20").accessibilityAdjustableAction { d in
            at = min(20, max(0, value + (d == .increment ? 1 : -1)))
        }
    }
}
private struct SetCamera: View {
    @Environment(Store.self) private var store
    var body: some View {
        SetPage("Camera") {
            SetSwitch("Use the darkroom", "Photos wait on a roll until you develop them. Slower, and nicer.", store.flag(\.dark))
            SetSwitch("Save copies to Photos", "Every photo you take also goes in your gallery.", store.flag(\.copies))
            SetSwitch("Start in black and white", nil, store.flag(\.mono))
            SetSwitch("Start with the flash on", nil, Binding(get: { store.data.flash ?? true }, set: { store.data.flash = $0 }))
        }
    }
}
private struct SetChats: View {
    @Environment(Store.self) private var store
    @State private var sure = false
    var body: some View {
        SetPage("Chats") {
            SetSwitch(
                "Show when I’m in their chat", "And when you’re writing.",
                Binding(get: { store.data.shy == false }, set: { store.data.shy = !$0 }))
            SetGo("Clear every chat", "From this iPhone. Your friends keep theirs.", red: true) { sure = true }.disabled(
                store.data.chats?.isEmpty != false)
            SetNote(
                "Chats are locked with keys only you and your friend have. Online, they’re kept for 30 days so a new iPhone can catch up.")
        }.confirmationDialog("Clear every chat from this iPhone? It can’t be undone.", isPresented: $sure, titleVisibility: .visible) {
            Button("Clear them", role: .destructive) {
                Feel.play(.gone); withAnimation { Array((store.data.chats ?? [:]).keys).forEach(store.forgetChat) }
            }
        }
    }
}
private struct SetStorage: View {
    @Environment(Store.self) private var store
    @State private var size = ""
    @State private var saved: Int?
    @State private var failed = false
    @State private var saving = false
    var body: some View {
        SetPage("Storage") {
            SetLine { LabeledContent("On this iPhone", value: size) }
            SetLine { LabeledContent("Photos you’ve taken", value: "\(store.data.shots.filter { !$0.ofMe && $0.example != true }.count)") }
            SetGo(
                "Save all my photos to Photos",
                failed
                    ? "Couldn’t save them. Allow Photos in iPhone Settings, then try again."
                    : saving
                        ? "Saving\(saved.map { ", \($0) so far" } ?? "")"
                        : saved.map { $0 == 1 ? "1 saved" : "\($0) saved" }
                            ?? "A copy of everything you’ve taken or posted.", keep
            ).disabled(saving)
            SetSwitch(
                "Example people", "Made-up friends, so there’s something to look at while you try it out.",
                Binding(
                    get: { store.hasCast },
                    set: { on in
                        withAnimation { if on { store.data.stay = true; store.bringCast() } else { store.dropExamples() } };
                        if on { Task { await store.dressCast() } }
                    }))
        }.font(.fig(20)).onAppear { size = store.size }
    }
    private func keep() {
        let ids = store.data.shots.filter { $0.stage != .roll && $0.example != true }.map(\.id) + (store.data.own ?? []).flatMap(\.files)
        saving = true; failed = false; saved = nil
        Task { @MainActor in
            defer { saving = false }
            guard case let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly), s == .authorized || s == .limited else {
                failed = true; Feel.play(.no); return
            }
            // One at a time, and only counted once Photos says it has it.
            var n = 0
            for id in ids {
                guard let d = store.raw(id) else { continue }
                do {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: d, options: nil)
                    }
                    n += 1; saved = n
                } catch { failed = true }
            }
            if failed || n == 0 && !ids.isEmpty { failed = true; Feel.play(.no) } else { withAnimation { saved = n }; Feel.play(.done) }
        }
    }
}
private struct SetBlocked: View {
    @Environment(Store.self) private var store
    var body: some View {
        SetPage("Blocked") {
            ForEach(store.blocked) { f in
                SetLine {
                    HStack(spacing: 12) {
                        FaceStamp(.name(f.name), size: 38); Text(f.name); Spacer();
                        Button("Unblock") { withAnimation { store.unblock(f) } }.foregroundStyle(Color.pencil)
                    }
                }
            }
        }.font(.fig(20))
    }
}
private struct SetLeave: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Online.self) private var online
    @State private var asking = false
    @State private var leaving = false
    @State private var trouble: String?
    var body: some View {
        SetPage("Leave") {
            SetNote(
                "This deletes your account, photos, chats and friends, here and online, and the key in your iCloud Keychain. Friends keep what’s already on their phones. It can’t be undone."
            )
            if let trouble { Text(trouble).font(.fig(17)).foregroundStyle(Color.pencil).padding(.bottom, 14) }
            Button(leaving ? "Deleting" : "Delete everything") { asking = true }.buttonStyle(InkButton()).disabled(leaving)
        }.confirmationDialog("Delete your account and everything in it?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                leaving = true
                Task { @MainActor in
                    defer { leaving = false }
                    if online.exists, store.data.phoned == true {
                        do { try await online.leave() } catch { trouble = Trouble.words(error); online.start(); return }
                    }
                    Feel.play(.gone);
                    withAnimation(.easeInOut(duration: 0.6)) {
                        router.paths = [:]; router.tab = .issue; store.startOver()
                    }
                }
            }
        }
    }
}
/// Your picture as one still photo, for people who aren't friends yet. Only made if you said they may see it.
@MainActor enum MenuFace {
    static func still(_ s: Store) -> UIImage? {
        guard s.data.strangers == true, let f = s.data.flip, let g = Reels.now(f, 0.6, s)?.first else { return nil }
        let size = CGSize(width: 480, height: 600), o = UIGraphicsImageRendererFormat(); o.scale = 1; o.opaque = true
        return UIGraphicsImageRenderer(size: size, format: o).image { _ in
            UIColor(f.back.color ?? .envelope).setFill(); UIRectFill(CGRect(origin: .zero, size: size));
            UIImage(cgImage: g).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

struct PrivacyScreen: View {
    private let all: [(String, String)] = [
        (
            "What we can’t see",
            "Posts, captions, names, comments and chats are locked on your phone and opened on your friends’ phones. Comments go to everyone who can see the post. Chats stay between two people. We pass them along and can’t open them. If you report something, that one thing is sent to us so a person can look at it."
        ),
        (
            "What we can see",
            "Your username and name, because that’s how friends find you, and your picture if you let strangers see it. Your phone number, scrambled, so one person has one account. How many people have papped you. Who asked to be your friend, and who you’ve blocked. When your phone connects, from which internet address, and how much it sends."
        ),
        (
            "Your face",
            "The face check runs on this iPhone. It checks that a real person is there, and it doesn’t work out who you are. It keeps one photo, on this iPhone only, so it can check that a new picture is still you. Nobody else ever gets it, friends and us included. If you switch on suggestions, your friends’ phones may ask \"Is this them?\" about their own photos. That happens on their phones, and we never get it. We keep no map of anyone’s face, and nobody can search for you with a photo."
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
            "Your key is in your own iCloud Keychain, and we never have it. Sign in to your Apple Account on a new iPhone and Papped comes back. Film you haven’t developed doesn’t. If you lose the key as well, nobody can open what it locked, us included."
        ),
        (
            "Deleting",
            "Deleting a post removes it from your friends’ phones the next time they open Papped. Deleting your account removes everything of yours online straight away. Somebody could still have taken a screenshot."
        ),
        ("Ads and tracking", "None."),
    ]
    var body: some View {
        SetPage("Privacy") {
            ForEach(all, id: \.0) { t, s in
                Text(t).font(.fig(23)).tracking(-0.4).padding(.top, 18);
                Text(s).font(.fig(17, .regular)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 5)
            }
        }
    }
}

#if DEBUG
    /// One page of settings, by name, to look at.
    struct SetTest: View {
        let which: String
        var body: some View {
            switch which {
            case "set-you": SetYou()
            case "set-who": SetWho()
            case "set-home": SetHome()
            case "set-look": SetLook()
            case "set-feel": SetFeel()
            case "set-camera": SetCamera()
            case "set-chats": SetChats()
            case "set-storage": SetStorage()
            case "set-leave": SetLeave()
            default: PrivacyScreen()
            }
        }
    }
#endif
