import SwiftUI
import UserNotifications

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
                        if let s = print.shot, s.ofMe {
                            Button("Put it on my profile", systemImage: "person.crop.circle") { store.data.top = s.id };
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

/// The example answer: how a question finds a friend of a friend.
struct Thread: View {
    @Environment(\.screen) private var screen
    @State private var string: CGFloat = 0
    var body: some View {
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    Text("Has anyone switched from engineering to design?").font(.fig(34)).tracking(-0.8).padding(.top, screen.top + 58)
                        .expose()
                    HStack(alignment: .top, spacing: 10) {
                        person("shore", "You", "asked", 0); person("saree", "Aisha", "your friend", 18);
                        person("hills", "Dev", "Aisha's cousin", 0)
                    }
                    .overlay(alignment: .top) {
                        GeometryReader { g in
                            Path { p in
                                let w = g.size.width; p.move(to: .init(x: w * 0.16, y: 10));
                                p.addQuadCurve(to: .init(x: w * 0.5, y: 28), control: .init(x: w * 0.33, y: 62));
                                p.addQuadCurve(to: .init(x: w * 0.84, y: 10), control: .init(x: w * 0.67, y: 54))
                            }
                            .trim(from: 0, to: string).stroke(Color.flashRed, style: .init(lineWidth: 2.5, lineCap: .round))
                        }
                    }.expose(0.15)
                    Text("\u{201C}I did it at 26. The scary part was the first six months. Call me, I'll tell you what I'd skip.\u{201D}")
                        .font(.pen(39)).lineSpacing(-3).expose(0.5)
                    Text("This one is an example. Place your own ad and it goes out with your next issue.").font(.fig(17, .regular))
                        .foregroundStyle(Color.soft).expose(0.7)
                }.padding(.horizontal, 22).padding(.bottom, 60).foregroundStyle(Color.ink)
            }.ignoresSafeArea(edges: .top).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.5).delay(0.7)) { string = 1 } }
    }
    private func person(_ a: String, _ n: String, _ r: String, _ y: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Photo(print: Print(id: a, asset: a, focus: .init(x: 0.6, y: 0.6))).frame(height: 122)
            Text(n).font(.pen(28)).padding(.top, 6);
            Text(r).font(.fig(13, .regular)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.8)
        }.padding(7).background(Color.card).shadow(color: .ink.opacity(0.25), radius: 7, y: 5).padding(.top, y).accessibilityElement(
            children: .combine)
    }
}

/// One picture, a name in red. Yours and your friends' look the same.
struct ProfileCover: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let title: String
    let photo: Print?
    let line: String
    let sub: String
    var papped: Int?
    var caught: Int?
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
                        .init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.3),
                        .init(color: .clear, location: 0.5), .init(color: .black.opacity(0.78), location: 0.86),
                    ], startPoint: .top, endPoint: .bottom)
            }
            Text(title).font(.fig(112, .semibold)).tracking(-7).lineLimit(1).minimumScaleFactor(0.35).foregroundStyle(Color.flashRed).frame(
                maxWidth: .infinity
            ).frame(height: 108).padding(.horizontal, 18).padding(.top, screen.top + 40)
            VStack(alignment: .leading, spacing: 8) {
                Text(line).font(.fig(44)).tracking(-1.6).lineSpacing(-6); Text(sub).font(.fig(17))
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
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var someone = false
    @State private var share: Image?
    @State private var text = ""
    private var cover: ProfileCover {
        let t = store.top;
        return ProfileCover(
            title: store.data.name, photo: t.map(store.print), line: t.map { "Caught,\nby \($0.by)." } ?? "Nobody has the pictures. Yet.",
            sub: t?.date.spoken.capitalizedFirst ?? "Someone else has to take the first one.", papped: store.pappedBy, caught: store.caught)
    }
    var body: some View {
        Page {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover
                            .overlay(alignment: .bottom) {
                                Menu {
                                    ForEach(store.names, id: \.self) { n in Button(n) { router.open(.camera(n)) } };
                                    Button("Someone else", systemImage: "plus") { someone = true }
                                } label: {
                                    Text("Let someone catch you").font(.fig(18)).foregroundStyle(Color.ink).frame(
                                        maxWidth: .infinity, minHeight: 54
                                    ).background(Color.card, in: Capsule())
                                }.padding(.horizontal, 20).padding(.bottom, 112)
                            }
                        Color.clear.frame(height: 46).id("numbers")
                        if !store.mine.isEmpty {
                            Text("Your magazine").font(.fig(32)).tracking(-0.7).padding(.horizontal, 22).padding(.bottom, 18)
                            Shelf(issues: store.mine).padding(.bottom, 50)
                        }
                        Prints(
                            caught: store.ofMe.map(store.print), shot: store.printed.map(store.print),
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
                Button {
                    router.go(.settings)
                } label: {
                    Image(systemName: "gearshape")
                }.accessibilityLabel("Settings")
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task(id: "\(store.top?.id.uuidString ?? "")\(store.data.name)") {
            share = nil; guard store.top != nil else { return }; try? await Task.sleep(for: .milliseconds(900));
            share = Darkcloth.image(cover, store: store, screen: screen)
        }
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
struct SettingsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Server.self) private var server
    @Environment(\.screen) private var screen
    @State private var name = ""
    @State private var asking = false
    @State private var signing = false
    @State private var blocked = false
    @State private var size = ""
    private var day: Int { store.data.pressDay ?? 1 }
    private var hour: Int { store.data.pressHour ?? 18 }
    var body: some View {
        Form {
            you; account; camera; press; people; rest
        }
        .fullScreenCover(isPresented: $signing) {
            SignUp(start: .phone) { n, adult in
                if adult { store.data.name = n; store.data.adult = true; name = n }
                signing = false;
                Task {
                    await server.rename(store.data.name); await server.sync(store)
                }
            }.environment(\.screen, screen)
        }
        .font(.fig(17)).scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()).navigationTitle("Settings").tint(
            .flashRed
        )
        .onAppear {
            name = store.data.name; size = store.size
        }.onDisappear(perform: rename)
        .confirmationDialog(
            "This deletes your account, and every photo, issue and friend. It can't be undone.", isPresented: $asking,
            titleVisibility: .visible
        ) {
            Button("Delete everything", role: .destructive) {
                Task {
                    // The server first. If that fails, nothing is deleted and we say so.
                    do { try await server.leave() } catch { server.trouble = "\(error.localizedDescription) Nothing was deleted."; return }
                    UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
                    withAnimation(.easeInOut(duration: 0.6)) {
                        router.paths = [:]; router.tab = .issue; store.startOver()
                    }
                }
            }
        }
        .alert("Notifications are off", isPresented: $blocked) {
            Button("OK") {}
        } message: {
            Text("Turn them on for Papped in the Settings app.")
        }
    }
    @ViewBuilder private var you: some View {
        Section {
            HStack(spacing: 14) {
                Group {
                    if let t = store.top {
                        Photo(print: store.print(t))
                    } else {
                        LinearGradient(colors: [.envelope, Color(red: 0.86, green: 0.55, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                    }
                }.frame(width: 50, height: 62).padding(4).background(.white).shadow(color: .black.opacity(0.2), radius: 3, y: 2)
                TextField("Your name", text: $name).font(.fig(26)).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(
                    .done
                ).onSubmit(rename)
            }.padding(.vertical, 4)
        } footer: {
            Text("This is your magazine's name on every profile and issue.")
        }
    }
    @ViewBuilder private var account: some View {
        Section {
            if server.signedIn {
                LabeledContent("Signed in", value: server.reachable ? "Connected" : "Can't reach Papped")
                Button("Sign out") { Task { await server.signOut() } }
            } else {
                Button("Sign in with your number") { signing = true }
            }
        } header: {
            Text("Account")
        } footer: {
            Text(
                server.signedIn
                    ? "Photos and issues reach your friends wherever they are."
                    : "Until you sign in, friends only get things when they're next to you.")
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
    @ViewBuilder private var press: some View {
        Section {
            Toggle("Remind me", isOn: Binding(get: { store.data.sunday ?? false }, set: { remind($0) }))
            SwiftUI.Picker(
                "Comes out on",
                selection: Binding(
                    get: { day },
                    set: {
                        store.data.pressDay = $0; if store.data.sunday == true { remind(true) }
                    })
            ) { ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) } }
            SwiftUI.Picker(
                "At",
                selection: Binding(
                    get: { hour },
                    set: {
                        store.data.pressHour = $0; if store.data.sunday == true { remind(true) }
                    })
            ) {
                ForEach(6...23, id: \.self) { h in
                    Text(
                        Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date())!.formatted(
                            date: .omitted, time: .shortened)
                    ).tag(h)
                }
            }
        } header: {
            Text("Your issue")
        } footer: {
            Text("One nudge a week, and only if you turn it on.")
        }
    }
    @ViewBuilder private var people: some View {
        Section {
            Toggle("Friends nearby can find me", isOn: Binding(get: { store.data.hidden != true }, set: { store.data.hidden = !$0 }))
            Button("How we keep it real") { router.go(.real) }
            NavigationLink("Privacy") { PrivacyScreen() }
        } header: {
            Text("People and privacy")
        } footer: {
            Text("Turn this off and nobody can add you or hand you photos.")
        }
    }
    @ViewBuilder private var rest: some View {
        if !store.blocked.isEmpty {
            Section("Blocked") {
                ForEach(store.blocked) { f in
                    HStack {
                        Text(f.name); Spacer(); Button("Unblock") { withAnimation { store.unblock(f) } }
                    }
                }
            }
        }
        Section("Storage") {
            LabeledContent("On this iPhone", value: size)
            LabeledContent("Photos", value: "\(store.data.shots.count)")
            if store.examples { Button("Remove the example issue") { withAnimation { store.dropExamples() } } }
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
        if store.data.joined, !name.trimmed.isEmpty, name.trimmed != store.data.name { store.data.name = name.trimmed }
    }
    private func remind(_ on: Bool) {
        let c = UNUserNotificationCenter.current()
        guard on else { store.data.sunday = false; c.removePendingNotificationRequests(withIdentifiers: ["sunday"]); return }
        Task { @MainActor in
            guard (try? await c.requestAuthorization(options: [.alert, .sound])) == true else {
                store.data.sunday = false; blocked = true; return
            }
            let n = UNMutableNotificationContent(); n.title = "It's \(Calendar.current.weekdaySymbols[day - 1]).";
            n.body = "Your issue comes out today."; n.sound = .default
            try? await c.add(
                UNNotificationRequest(
                    identifier: "sunday", content: n,
                    trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, weekday: day), repeats: true)))
            store.data.sunday = true
        }
    }
}

struct PrivacyScreen: View {
    var body: some View {
        Form {
            Section("What's kept") {
                Text("Your name, your photos, your issues and the friends you've added. All of it is on this iPhone.")
            }
            Section("What leaves this iPhone") {
                Text(
                    "Photos and issues go straight to a friend's phone when you're next to each other, and wherever you choose when you tap share. Papped has no server, no ads and no tracking."
                )
            }
            Section("Reports") {
                Text(
                    "Anything you report disappears from this iPhone straight away. The report is kept here, because there's nowhere to send it yet."
                )
            }
            Section("Deleting") {
                Text("Deleting your account in Settings removes everything at once. Copies you've already given to friends stay with them.")
            }
        }.font(.fig(17)).scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()).navigationTitle("Privacy")
    }
}
