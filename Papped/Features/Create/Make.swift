import SwiftUI

extension Story.Kind {
    var name: String {
        switch self {
        case .photo: "One big photo";
        case .roll: "A roll of film";
        case .prints: "Prints";
        case .words: "Just words"
        }
    }
    var icon: String {
        switch self {
        case .photo: "photo";
        case .roll: "film";
        case .prints: "rectangle.portrait.on.rectangle.portrait";
        case .words: "textformat"
        }
    }
    var limit: Int { self == .photo ? 1 : 24 }
}

/// The desk where your next issue gets made.
struct MakeScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    @State private var cover = false
    @State private var preview = false
    @State private var sure = false
    @State private var clearing = false

    var body: some View {
        let d = store.draft, w = screen.size.width
        Page {
            List {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Issue \(store.nextNumber)").font(.fig(84)).tracking(-4.6)
                    Text(
                        d.isBlank
                            ? "An issue is one edition of your magazine. Start with the cover, then add stories."
                            : "Tap anything to change it."
                    ).font(.fig(18, .regular)).foregroundStyle(Color.soft)
                }.plainRow().padding(.top, 8)
                Button {
                    cover = true
                } label: {
                    MiniCover(issue: d, width: w * 0.5, prompts: true).shadow(color: .black.opacity(0.3), radius: 14, y: 9).rotationEffect(
                        .degrees(-1.4)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil").font(.system(size: 19, weight: .semibold)).frame(width: 50, height: 50).glassEffect(
                            .regular.interactive(), in: .circle
                        ).offset(x: 18, y: 14)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).frame(maxWidth: .infinity).padding(.vertical, 20).plainRow().accessibilityLabel("Edit the cover")
                if !d.stories.isEmpty { Text("Stories inside").font(.fig(34)).tracking(-0.9).plainRow().padding(.top, 18) }
                ForEach(d.stories) { s in
                    Button {
                        router.go(.story(s.id))
                    } label: {
                        StoryRow(story: s)
                    }.buttonStyle(.plain).plainRow()
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                withAnimation(.settle) { store.draft.stories.removeAll { $0.id == s.id } }
                            }
                        }
                }.onMove { store.draft.stories.move(fromOffsets: $0, toOffset: $1) }
                Menu {
                    let a = Assignment.thisWeek()
                    Button("This week's assignment", systemImage: "scope") {
                        let s = Story(kind: .prints, title: a.title, tone: .paper);
                        withAnimation(.settle) { store.draft.stories.append(s) }; router.go(.story(s.id))
                    }
                    ForEach(Story.Kind.allCases, id: \.self) { k in
                        Button(k.name, systemImage: k.icon) {
                            let s = Story(kind: k, tone: k == .words ? .red : .paper);
                            withAnimation(.settle) { store.draft.stories.append(s) }; router.go(.story(s.id))
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "plus"); Text("Add a story")
                    }.font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 58).overlay(
                        Capsule().stroke(Color.ink, lineWidth: 1.5)
                    ).contentShape(Capsule())
                }.plainRow().padding(.top, 10)
                if d.stories.count > 1 {
                    Text("hold a story to move it, swipe to bin it").font(.pen(28)).foregroundStyle(Color.pencil).plainRow()
                }
                Button("Publish") { sure = true }.buttonStyle(InkButton()).disabled(!ready).opacity(ready ? 1 : 0.4).plainRow().padding(
                    .top, 6)
                Text(
                    ready
                        ? (store.friends.isEmpty
                            ? "You can send it to anyone as a PDF. Friends you add get it on their phone."
                            : "Your friends get it next time you're together.") : "It needs a photo on the cover first."
                ).font(.fig(16, .regular)).foregroundStyle(Color.soft).plainRow()
                if d.isBlank, store.examples {
                    Button("Start from the example instead") { withAnimation(.settle) { store.editAgain(.example) } }.font(.fig(17))
                        .foregroundStyle(Color.pencil).plainRow()
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()).foregroundStyle(Color.ink)
            .scrollIndicators(.hidden).environment(\.defaultMinListRowHeight, 10)
        } glass: {
            EmptyView()
        }
        .toolbar {
            if !d.isBlank {
                ToolbarItem(placement: .topBarLeading) { Button("Clear") { clearing = true } }
                ToolbarItem(placement: .topBarTrailing) { Button("Preview") { preview = true } }
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $cover) { CoverEditor().environment(\.screen, screen) }
        .fullScreenCover(isPresented: $preview) { PreviewIssue().environment(\.screen, screen) }
        .task { if Camera.isTest, Camera.testScreen == "cover" { try? await Task.sleep(for: .milliseconds(500)); cover = true } }
        .alert("Publish issue \(store.nextNumber)?", isPresented: $sure) {
            Button("Publish") {
                let i = store.publish(); withAnimation(.easeInOut(duration: 0.7)) { router.out = i }
            }; Button("Not yet", role: .cancel) {}
        } message: {
            Text(
                store.friends.isEmpty
                    ? "It goes on your newsstand."
                    : "It goes to \(store.friends.count == 1 ? store.friends[0].name : "your \(store.friends.count) friends") when you're next together."
            )
        }
        .confirmationDialog("Clear everything on this issue? Your photos stay.", isPresented: $clearing, titleVisibility: .visible) {
            Button("Clear it", role: .destructive) { withAnimation(.settle) { store.draft = Issue() } }
        }
    }
    private var ready: Bool { store.draft.cover != nil }
}
extension View {
    func plainRow() -> some View {
        listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(.init(top: 6, leading: 22, bottom: 6, trailing: 22))
    }
}
struct StoryRow: View {
    let story: Story
    var body: some View {
        HStack(spacing: 16) {
            Group {
                if let p = story.pics.first {
                    Photo(print: p.print())
                } else {
                    story.tone == .paper ? Color(red: 0.88, green: 0.85, blue: 0.79) : story.tone.color
                }
            }.frame(width: 62, height: 78).overlay {
                if story.pics.isEmpty { Image(systemName: story.kind.icon).foregroundStyle(story.tone.text.opacity(0.7)) }
            }.padding(5).background(Color.card).shadow(color: .black.opacity(0.22), radius: 5, y: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(!story.title.isEmpty ? story.title : !story.text.isEmpty ? story.text : story.kind.name).font(.fig(22)).tracking(-0.4)
                    .lineLimit(2)
                Text(story.pics.count > 1 ? "\(story.kind.name), \(story.pics.count) photos" : story.kind.name).font(.fig(15, .regular))
                    .foregroundStyle(Color.soft)
            }
            Spacer(minLength: 0); Image(systemName: "chevron.right").foregroundStyle(Color.soft)
        }.padding(.vertical, 4).contentShape(Rectangle())
    }
}

/// Type straight onto the cover. Drag the photo to move it, pinch to crop.
struct CoverEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.screen) private var screen
    @State private var picking = false
    @State private var from: Pic?
    @FocusState private var typing: Bool
    var body: some View {
        @Bindable var store = store
        let d = store.draft
        Page {
            ZStack {
                Color.paper
                IssueCover(issue: d, edit: $store.draft, prompts: true).focused($typing)
                    .background { Color.clear }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8).onChanged { v in
                            guard let c = store.draft.cover else { return }
                            let f = from ?? c; if from == nil { from = c }
                            store.draft.cover?.x = min(1, max(0, f.x - v.translation.width / 260));
                            store.draft.cover?.y = min(1, max(0, f.y - v.translation.height / 420))
                        }.onEnded { _ in from = nil }
                    )
                    .simultaneousGesture(
                        MagnifyGesture().onChanged { v in
                            guard let c = store.draft.cover else { return }
                            let f = from ?? c; if from == nil { from = c }
                            store.draft.cover?.zoom = min(4, max(1, f.zoom * v.magnification))
                        }.onEnded { _ in from = nil })
            }.frame(width: screen.size.width, height: screen.size.height).physical()
        } glass: {
            VStack {
                Spacer()
                if typing {
                    HStack {
                        Spacer();
                        Button {
                            typing = false
                        } label: {
                            Text("Done typing").font(.fig(17)).frame(minHeight: 32)
                        }.buttonStyle(.glass).tint(.ink)
                    }.padding(14)
                }
                if !typing {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                ForEach(Ink.allCases, id: \.self) { k in
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.4)) { self.store.draft.ink = k }
                                    } label: {
                                        Circle().fill(k.color).overlay(Circle().stroke(.black.opacity(0.2))).padding(4).overlay(
                                            Circle().stroke(Color.ink, lineWidth: d.ink == k ? 2.5 : 0)
                                        ).frame(width: 40, height: 40)
                                    }.buttonStyle(.plain).accessibilityLabel("\(k.rawValue) title").accessibilityAddTraits(
                                        d.ink == k ? .isSelected : [])
                                }
                            }.padding(.horizontal, 7).frame(height: 54).glassEffect(.regular, in: .capsule)
                            Button {
                                dismiss()
                            } label: {
                                Text("Done").font(.fig(17)).foregroundStyle(Color.card).frame(maxWidth: .infinity, minHeight: 40)
                            }.buttonStyle(.glassProminent).tint(.flashRed)
                        }
                        GlassEffectContainer(spacing: 8) {
                            HStack(spacing: 8) {
                                Button {
                                    picking = true
                                } label: {
                                    Label("Photo", systemImage: "photo").frame(maxWidth: .infinity, minHeight: 34)
                                }
                                Button {
                                    withAnimation(.settle) {
                                        let a = Layout.allCases; self.store.draft.layout = a[(a.firstIndex(of: d.layout)! + 1) % a.count]
                                    }
                                } label: {
                                    Label("Layout", systemImage: "text.alignleft").frame(maxWidth: .infinity, minHeight: 34)
                                }
                                Button {
                                    withAnimation(.easeInOut(duration: 0.4)) { self.store.draft.lightText.toggle() }
                                } label: {
                                    Label(d.lightText ? "White" : "Black", systemImage: "circle.lefthalf.filled").frame(
                                        maxWidth: .infinity, minHeight: 34)
                                }
                            }.font(.fig(15)).labelStyle(.titleAndIcon).buttonStyle(.glass).tint(.ink)
                        }
                    }.padding(.horizontal, 14).transition(.opacity)
                }
            }.animation(.easeInOut(duration: 0.3), value: typing)
        }
        .statusBarHidden()
        .sheet(isPresented: $picking) { Picker(limit: 1, chosen: d.cover.map { [$0] } ?? []) { p in self.store.draft.cover = p.first } }
        .sensoryFeedback(.selection, trigger: d.ink).sensoryFeedback(.selection, trigger: d.layout)
    }
}

struct StoryEditor: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: UUID
    @State private var picking = false
    @State private var binning = false
    @State private var from: Pic?
    var body: some View {
        if let n = store.draft.stories.firstIndex(where: { $0.id == id }) {
            let s = store.draft.stories[n], w = screen.size.width
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if s.kind == .photo {
                            if let p = s.pics.first {
                                Photo(print: p.print()).frame(height: w * 1.1).overlay(alignment: .bottomTrailing) {
                                    Button("Change") { picking = true }.font(.fig(16)).buttonStyle(.glass).tint(.ink).padding(14)
                                }
                                .gesture(
                                    DragGesture(minimumDistance: 14).onChanged { v in
                                        let f = from ?? p; if from == nil { from = p };
                                        set {
                                            $0.pics[0].x = min(1, max(0, f.x - v.translation.width / 240));
                                            $0.pics[0].y = min(1, max(0, f.y - v.translation.height / 300))
                                        }
                                    }.onEnded { _ in from = nil }
                                )
                                .accessibilityLabel("Photo. Drag to move it")
                            } else {
                                slot(w * 0.8).padding(.horizontal, 22)
                            }
                        } else if s.kind == .roll, !s.pics.isEmpty {
                            RollStrip(pics: s.pics)
                        }
                        VStack(alignment: .leading, spacing: 14) {
                            TextField(
                                "", text: bind(\.title), prompt: Text("Title").foregroundStyle(s.tone.text.opacity(0.4)), axis: .vertical
                            ).font(.fig(s.kind == .words ? 56 : s.kind == .prints ? 62 : 44)).tracking(-1.8).lineSpacing(-6)
                            TextField(
                                "", text: bind(\.text),
                                prompt: Text("Tell people what happened").foregroundStyle(s.tone.text.opacity(0.45)), axis: .vertical
                            ).font(.fig(21))
                        }.padding(.horizontal, 22).padding(.top, s.kind == .words || s.kind == .prints ? 60 : 0)
                        HStack(spacing: 12) {
                            ForEach(Tone.allCases, id: \.self) { t in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.5)) { set { $0.tone = t } }
                                } label: {
                                    Circle().fill(t.color).overlay(Circle().stroke(s.tone.text.opacity(0.35))).padding(4).overlay(
                                        Circle().stroke(s.tone.text, lineWidth: s.tone == t ? 2.5 : 0)
                                    ).frame(width: 44, height: 44)
                                }.buttonStyle(.plain).accessibilityLabel("\(t.rawValue) page").accessibilityAddTraits(
                                    s.tone == t ? .isSelected : [])
                            }
                        }.padding(.horizontal, 20)
                        if s.kind == .prints || s.kind == .roll {
                            LazyVGrid(columns: [.init(spacing: 16), .init()], spacing: 20) {
                                ForEach(Array(s.pics.enumerated()), id: \.offset) { i, p in
                                    VStack(alignment: .leading, spacing: 0) {
                                        Photo(print: p.print()).frame(height: 176)
                                        TextField(
                                            "",
                                            text: Binding(
                                                get: { store.draft.stories.first { $0.id == id }?.pics[safe: i]?.caption ?? "" },
                                                set: { t in set { if $0.pics.indices.contains(i) { $0.pics[i].caption = t } } }),
                                            prompt: Text("write on it").foregroundStyle(Color.soft)
                                        ).font(.pen(27)).foregroundStyle(Color.ink).frame(height: 46).padding(.horizontal, 4)
                                    }.padding([.horizontal, .top], 9).background(Color.card).shadow(
                                        color: .black.opacity(0.22), radius: 8, y: 5
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            withAnimation(.settle) { set { $0.pics.remove(at: i) } }
                                        } label: {
                                            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ink)
                                                .frame(width: 34, height: 34)
                                        }.glassEffect(.regular.interactive(), in: .circle).padding(14).accessibilityLabel(
                                            "Take it off the page")
                                    }
                                }
                                if s.pics.count < s.kind.limit { slot(235) }
                            }.padding(.horizontal, 20)
                        }
                    }.foregroundStyle(s.tone.text).padding(.bottom, 60).padding(
                        .top, s.kind == .photo && !s.pics.isEmpty ? 0 : screen.top + 50)
                }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).ignoresSafeArea(edges: .top).background(
                    s.tone.color.ignoresSafeArea())
            } glass: {
                EmptyView()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        binning = true
                    } label: {
                        Image(systemName: "trash")
                    }.accessibilityLabel("Delete this story")
                }
            }
            .confirmationDialog("Delete this story?", isPresented: $binning, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    router.back(); store.draft.stories.removeAll { $0.id == id }
                }
            }
            .sheet(isPresented: $picking) { Picker(limit: s.kind.limit, chosen: s.pics) { p in set { $0.pics = p } } }
        }
    }
    private func slot(_ h: CGFloat) -> some View {
        Button {
            picking = true
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 26)); Text("Add photos").font(.fig(17))
            }.frame(maxWidth: .infinity).frame(height: h).overlay(Rectangle().strokeBorder(style: .init(lineWidth: 1.5, dash: [6, 5])))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func set(_ f: (inout Story) -> Void) {
        guard let i = store.draft.stories.firstIndex(where: { $0.id == id }) else { return }; var d = store.draft; f(&d.stories[i]);
        store.draft = d
    }
    private func bind(_ k: WritableKeyPath<Story, String>) -> Binding<String> {
        Binding(get: { store.draft.stories.first { $0.id == id }?[keyPath: k] ?? "" }, set: { v in set { $0[keyPath: k] = v } })
    }
}
extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

/// Pick from photos people actually took in Papped.
struct Picker: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    let limit: Int
    @State var chosen: [Pic]
    var done: ([Pic]) -> Void
    init(limit: Int, chosen: [Pic], done: @escaping ([Pic]) -> Void) {
        self.limit = limit; _chosen = State(initialValue: chosen); self.done = done
    }
    var body: some View {
        let own = (store.printed + store.ofMe).map(store.pic), ex = own.isEmpty && store.examples ? unique(Issue.example.pics) : []
        NavigationStack {
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if own.isEmpty {
                            Text("You haven't printed any photos yet.").font(.fig(24))
                            Button("Open the camera") {
                                dismiss(); router.open(.camera(nil))
                            }.buttonStyle(InkButton())
                            if !ex.isEmpty { Text("or try it with the example photos").font(.pen(30)).foregroundStyle(Color.pencil) }
                        }
                        LazyVGrid(columns: [.init(spacing: 8), .init(spacing: 8), .init()], spacing: 8) {
                            ForEach(own + ex, id: \.key) { p in
                                let on = chosen.contains { $0.key == p.key }
                                Button {
                                    tap(p, on)
                                } label: {
                                    Photo(print: p.print()).frame(height: 148).overlay { GreaseRing(on: on, width: 5).padding(6) }
                                }.buttonStyle(.plain).accessibilityLabel(p.caption).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }.padding(18).foregroundStyle(Color.ink)
                }.background(Color.paper.ignoresSafeArea())
            } glass: {
                EmptyView()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } };
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use \(limit == 1 ? "it" : "\(chosen.count)")") {
                        done(chosen); dismiss()
                    }.disabled(chosen.isEmpty)
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        }.tint(.ink).presentationDetents([.large])
    }
    private func unique(_ p: [Pic]) -> [Pic] { var s = Set<String>(); return p.filter { s.insert($0.key).inserted } }
    private func tap(_ p: Pic, _ on: Bool) {
        if limit == 1 {
            chosen = on ? [] : [p]
        } else if on {
            chosen.removeAll { $0.key == p.key }
        } else if chosen.count < limit {
            chosen.append(p)
        }
    }
}

struct PreviewIssue: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        var i = store.draft; i.number = store.nextNumber
        return Page {
            ScrollView {
                VStack(spacing: 0) {
                    IssueCover(issue: i); ForEach(i.stories) { StoryView(story: $0) }
                }.background(Color.paper)
            }.scrollIndicators(.hidden).ignoresSafeArea()
        } glass: {
            VStack {
                HStack {
                    Spacer();
                    Button {
                        dismiss()
                    } label: {
                        Text("Done").font(.fig(17)).frame(minHeight: 32)
                    }.buttonStyle(.glass).tint(.ink)
                }.padding(.horizontal, 14); Spacer()
            }
        }.statusBarHidden()
    }
}

/// It's out.
struct Out: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let issue: Issue
    @State private var file: URL?
    @State private var up = false
    var body: some View {
        Page {
            ZStack {
                Tone.red.color
                VStack(spacing: 34) {
                    Text("Issue \(issue.number) is out.").font(.fig(46)).tracking(-1.6).foregroundStyle(Color.card).expose(0.2)
                    MiniCover(issue: issue, width: screen.size.width * 0.58).shadow(color: .black.opacity(0.45), radius: 22, y: 14)
                        .rotationEffect(.degrees(up ? -2.5 : 0)).offset(y: up ? 0 : 70).opacity(up ? 1 : 0).brightness(up ? 0 : 0.35)
                }.padding(.bottom, 150)
            }.ignoresSafeArea()
        } glass: {
            VStack(spacing: 12) {
                Spacer()
                if let file {
                    ShareLink(item: file) {
                        Text("Send it to someone").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 46)
                    }.buttonStyle(.glassProminent).tint(.card).transition(.opacity)
                }
                Button {
                    router.home(.issue); withAnimation(.easeInOut(duration: 0.6)) { router.out = nil }
                } label: {
                    Text("Read it").font(.fig(18)).foregroundStyle(Color.ink).frame(
                        maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.glass)
            }.padding(.horizontal, 22).padding(.bottom, 14)
        }
        .onAppear { withAnimation(.timingCurve(0.16, 0.7, 0.1, 1, duration: 1.6).delay(0.5)) { up = true } }
        .task {
            try? await Task.sleep(for: .seconds(2.2)); let f = Press.pdf(issue, store: store, screen: screen);
            withAnimation(.easeInOut) { file = f }
        }
        .sensoryFeedback(.success, trigger: up)
    }
}
