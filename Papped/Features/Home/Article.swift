import SwiftUI

extension Article {
    /// Whose it is, and when.
    var byline: String {
        isExample
            ? "An example"
            : (owner.isEmpty ? "" : ownerID.isEmpty ? "By you, " : "By \(owner), ") + date.formatted(.dateTime.day().month(.wide))
    }
}

/// The front of an article. Pass `edit` and every word on it can be typed over where it sits.
struct ArticleCover: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let issue: Article
    var edit: Binding<Article>?
    var prompts = false
    /// Moves the title down when there are buttons above it.
    var drop: CGFloat = 0
    /// What to say under the title instead of who wrote it.
    var note: String?
    /// Home draws its own title, because that one doesn't leave when the photo does.
    var titled = true

    var body: some View {
        let s = screen.size, tone = issue.lightText ? Color.card : Color.ink
        ZStack(alignment: .top) {
            Group {
                if let c = issue.cover {
                    Photo(print: c.print())
                } else {
                    LinearGradient(colors: [.envelope, Color(red: 0.86, green: 0.55, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                }
            }.modifier(Parallax(on: edit == nil && !still))
            if issue.cover != nil, issue.lightText {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(issue.layout == .high ? 0.5 : 0.04), location: 0), .init(color: .clear, location: 0.5),
                        .init(color: .black.opacity(issue.layout == .high ? 0.2 : 0.74), location: 0.86),
                    ], startPoint: .top, endPoint: .bottom
                ).allowsHitTesting(false)
            }
            if !titled || issue.lightText && issue.cover != nil && issue.layout != .high {
                // The same shade on every photo, so the title reads as well on a white sky as on a dark street.
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.66), location: 0), .init(color: .black.opacity(0.5), location: 0.1),
                        .init(color: .black.opacity(0.22), location: 0.22),
                        .init(color: .clear, location: 0.38),
                    ], startPoint: .top, endPoint: .bottom
                ).allowsHitTesting(false)
            }
            VStack(alignment: .leading, spacing: 0) {
                word(\.masthead, "Papped", .fig(112, .semibold)).tracking(-8).lineLimit(1).minimumScaleFactor(0.3).multilineTextAlignment(
                    .center
                ).foregroundStyle(issue.ink.color).frame(maxWidth: .infinity).frame(height: 108).opacity(titled ? 1 : 0)
                HStack {
                    Text(note ?? issue.byline); Spacer();
                    if note == nil, issue.shooters > 1 {
                        Text("Shot by \(issue.shooters) people")
                    }
                }.font(.fig(15)).foregroundStyle(topInk)
                word(\.line, prompts ? "A line under the title" : "", .fig(21)).foregroundStyle(topInk).shadow(
                    color: .black.opacity(issue.lightText && issue.cover != nil ? 0.55 : 0), radius: 7
                ).padding(.top, 28).frame(
                    maxWidth: s.width * 0.72, alignment: .leading)
                if issue.layout == .high { head(tone).padding(.top, 20) }
            }.padding(.horizontal, 18).padding(.top, screen.top + 6 + drop)
            if issue.layout != .high {
                head(tone).padding(.horizontal, 20).padding(.bottom, !titled ? 196 : edit == nil ? 128 : 178).frame(
                    maxWidth: .infinity, maxHeight: .infinity, alignment: issue.layout == .low ? .bottomLeading : .bottom)
            }
        }.frame(width: s.width, height: s.height).clipped().modifier(
            Dark(on: issue.cover != nil && issue.lightText && !still && edit == nil))
    }
    private var topInk: Color {
        issue.layout == .high && issue.lightText ? .card : !issue.lightText || issue.cover == nil ? .ink : .card
    }
    private func head(_ c: Color) -> some View {
        VStack(alignment: issue.layout == .centre ? .center : .leading, spacing: 12) {
            word(\.headline, prompts ? "Your headline" : "", .fig(56)).tracking(-2).lineHeight(
                edit == nil ? .multiple(factor: 0.98) : .normal
            ).multilineTextAlignment(
                issue.layout == .centre ? .center : .leading)
            if note == nil, let by = issue.cover?.by, !by.isEmpty, by != issue.owner { Text("Cover by \(by)").font(.fig(17)) }
        }.foregroundStyle(issue.cover == nil ? .ink : c)
    }
    @ViewBuilder private func word(_ k: WritableKeyPath<Article, String>, _ prompt: String, _ f: Font) -> some View {
        if let edit {
            TextField(
                "", text: edit[dynamicMember: k], prompt: Text(prompt.isEmpty ? "Write here" : prompt).foregroundStyle(.gray),
                axis: k == \.masthead ? .horizontal : .vertical
            ).font(f)
        } else if !issue[keyPath: k].isEmpty {
            Text(issue[keyPath: k]).font(f).fixedSize(horizontal: false, vertical: k != \.masthead)
        } else if !prompt.isEmpty {
            Text(prompt).font(f).opacity(0.8)
        }
    }
}
/// A photo the clock has to stay readable on.
private struct Dark: ViewModifier {
    let on: Bool
    @ViewBuilder func body(content: Content) -> some View { if on { content.underClock() } else { content } }
}
struct Parallax: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.visualEffect { v, g in
                v.offset(y: max(0, -g.frame(in: .scrollView).minY) * 0.35).scaleEffect(
                    1 + max(0, g.frame(in: .scrollView).minY) / 900, anchor: .bottom)
            }
        } else {
            content
        }
    }
}
/// A real cover, shrunk.
struct MiniCover: View {
    @Environment(\.screen) private var screen
    let issue: Article
    let width: CGFloat
    var prompts = false
    var body: some View {
        let k = width / screen.size.width
        ArticleCover(issue: issue, prompts: prompts).environment(\.still, true).scaleEffect(k, anchor: .topLeading).frame(
            width: width, height: screen.size.height * k, alignment: .topLeading
        ).clipped()
            .allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel(
                "\(issue.masthead), \(issue.byline). \(issue.headline)")
    }
}

/// One part of an article, laid out by its kind.
struct StoryView: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    let story: Story
    var show: (Print) -> Void = { _ in }
    var sheet: () -> Void = {}
    var body: some View {
        let w = screen.size.width
        VStack(alignment: .leading, spacing: 0) {
            switch story.kind {
            case .photo:
                if let p = story.pics.first {
                    Button {
                        show(p.print())
                    } label: {
                        Photo(print: p.print()).frame(height: w * 1.32)
                    }.buttonStyle(Dips()).burnIn()
                }
                words(44).padding(.vertical, 34)
            case .roll:
                words(
                    44, note: story.pics.count == 1 ? "One frame" : "See the contact sheet, \(story.pics.count) frames",
                    first: AnyView(RollStrip(pics: story.pics).padding(.vertical, 22))
                )
                .contentShape(Rectangle()).onTapGesture(perform: sheet).accessibilityAddTraits(.isButton).padding(.bottom, 54)
            case .prints:
                if !story.title.isEmpty {
                    Text(story.title).font(.fig(84)).tracking(-4.6).lineLimit(2).minimumScaleFactor(0.5).padding(.horizontal, 20).padding(
                        .top, 44
                    ).padding(.bottom, 22).floatIn()
                }
                if !story.text.isEmpty { Text(story.text).font(.fig(20)).padding(.horizontal, 22).padding(.bottom, 26).floatIn(0.1) }
                ForEach(Array(story.pics.enumerated()), id: \.offset) { i, p in
                    let pw = w * [0.8, 0.62, 0.88][i % 3], pr = p.print(i)
                    Button {
                        show(pr)
                    } label: {
                        PrintCard(print: pr, height: (pw - 20) * 1.25)
                    }.buttonStyle(Dips()).zoomFrom(pr.id).frame(width: pw)
                        .rotationEffect(.degrees([-1.6, 1.8, -0.8][i % 3])).floatIn(
                            x: [-34, 34, 0][i % 3], y: 44, turn: [-3, 3, 1.5][i % 3]
                        )
                        .frame(maxWidth: .infinity, alignment: [.leading, .trailing, .center][i % 3]).padding(.horizontal, 20).padding(
                            .bottom, 50)
                }
            case .words: words(60).padding(.vertical, 76)
            }
        }.foregroundStyle(story.tone.text).frame(width: w, alignment: .leading).background { Stock(story.tone.color) }
    }
    private func words(_ s: CGFloat, note: String = "", first: AnyView? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let first { first }
            if !story.title.isEmpty {
                Text(story.title).font(.fig(s)).tracking(-s * 0.034).lineHeight(.multiple(factor: 0.98)).padding(.horizontal, 22).floatIn()
            }
            if !story.text.isEmpty {
                Text(story.text).font(.fig(story.title.isEmpty ? 25 : 20)).padding(.horizontal, 22).padding(
                    .top, story.title.isEmpty ? 0 : 14
                ).floatIn(0.12)
            }
            if !note.isEmpty { Text(note).font(.fig(17, .regular)).opacity(0.72).padding(.horizontal, 22).padding(.top, 6) }
        }
    }
}

/// A strip of negatives that unspools as you reach it, then keeps turning, slowly.
struct RollStrip: View {
    @Environment(\.screen) private var screen
    @Environment(\.still) private var still
    @Environment(\.accessibilityReduceMotion) private var calm
    let pics: [Pic]
    @State private var start: Date?
    @State private var seen = false
    private let cell: CGFloat = 189
    var body: some View {
        let w = screen.size.width, n = max(1, pics.count), copies = Int(ceil((w + 80) / (cell * CGFloat(n)))) + 1, loop = cell * CGFloat(n)
        let strip = HStack(spacing: 0) {
            ForEach(0..<(copies * n), id: \.self) { i in
                Photo(print: pics.isEmpty ? Print(id: "e") : pics[i % n].print(i)).frame(width: cell - 7, height: 156).padding(.trailing, 7)
            }
        }.padding(.vertical, 24).background { Stock(.film) }.overlay {
            VStack {
                Holes().padding(.top, 3); Spacer(); Holes().padding(.bottom, 3)
            }
        }.drawingGroup()
        TimelineView(.animation(minimumInterval: nil, paused: calm || still || !seen)) { t in
            let e = start.map { max(0, t.date.timeIntervalSince($0)) } ?? 0
            strip.offset(x: -(CGFloat(15 * e + 520 * (1 - exp(-e * 1.15)))).truncatingRemainder(dividingBy: loop) - 20)
        }
        .frame(width: w + 40, height: 204, alignment: .leading).clipped().rotationEffect(.degrees(1.6)).frame(width: w, height: 218).shadow(
            color: .black.opacity(0.28), radius: 9, y: 6
        )
        .onScrollVisibilityChange(threshold: 0.15) { v in
            seen = v; if v, start == nil { start = Date() }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("A roll of \(pics.count) photos")
    }
}

/// Covers in a row. The one in front is lit, the rest wait.
struct Shelf: View {
    @Environment(\.screen) private var screen
    @Environment(Router.self) private var router
    let issues: [Article]
    var body: some View {
        let w = screen.size.width
        Sideways {
            HStack(alignment: .top, spacing: 16) {
                ForEach(issues) { i in
                    Button {
                        router.go(.read(i.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            MiniCover(issue: i, width: w * 0.56).shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                            Text(
                                i.byline
                            ).font(.fig(17))
                        }.contentShape(Rectangle())
                    }.buttonStyle(Dips()).zoomFrom(i.id.uuidString)
                        .scrollTransition(.interactive, axis: .horizontal) { v, t in
                            v.scaleEffect(1 - abs(t.value) * 0.08).brightness(-abs(t.value) * 0.22)
                        }
                }
            }.scrollTargetLayout()
        }.contentMargins(.horizontal, 22, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
            .scrollClipDisabled()
    }
}

/// One whole article, from the cover down.
struct Reader: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let id: UUID
    @State private var reporting = false
    @State private var replacing = false
    @State private var deleting = false
    var body: some View {
        if let i = store.issue(id) {
            Page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ArticleCover(issue: i, drop: 40)
                        ForEach(i.stories) { s in
                            StoryView(story: s, show: { router.go(.photo($0)) }, sheet: { router.go(.sheet(s.title, s.pics)) }).modifier(
                                TurnsOver())
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("The end.").font(.fig(64)).tracking(-2.8).lineHeight(.multiple(factor: 0.98))
                            Text(
                                i.isExample
                                    ? "An example, so you can see how one reads."
                                    : "Out \(i.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))."
                            ).font(.fig(19, .regular)).foregroundStyle(Color.soft)
                            if i.isExample { Button("Make one like it") { copy(i) }.buttonStyle(InkButton()).padding(.top, 12) }
                        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 64)
                    }.background { Stock(.paper) }
                }.scrollIndicators(.hidden).ignoresSafeArea(edges: .top).onPaper()
            } glass: {
                EmptyView()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(
                            item: Later(name: "\(i.masthead).jpg") {
                                Darkcloth.file(ArticleCover(issue: i), i.masthead, store: store, screen: screen)
                            },
                            preview: SharePreview(i.masthead)
                        ) { Label("Just the cover", systemImage: "photo") }
                        ShareLink(
                            item: Later(name: "\(i.headline.isEmpty ? i.masthead : i.headline).pdf") {
                                Press.pdf(i, store: store, screen: screen)
                            },
                            preview: SharePreview(i.headline.isEmpty ? i.masthead : i.headline)
                        ) { Label("The whole article, as a PDF", systemImage: "book.pages") }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Send this article")
                }
                if !i.isExample {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if i.ownerID.isEmpty {
                                Button("Edit it again", systemImage: "pencil") { copy(i) }
                            } else {
                                Button("Report", systemImage: "flag") { reporting = true }
                            }; Button("Delete", systemImage: "trash", role: .destructive) { deleting = true }
                        } label: {
                            Image(systemName: "ellipsis")
                        }.accessibilityLabel("More")
                    }
                }
            }
            .confirmationDialog("This replaces the article you’re writing now.", isPresented: $replacing, titleVisibility: .visible) {
                Button("Replace it", role: .destructive) { copy(i) }
            }
            .confirmationDialog("Delete this article for good?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    router.back(); store.drop(i)
                }
            }
            .modifier(
                Reporting(
                    on: $reporting, friend: store.friends.first { $0.id == i.ownerID }, about: i.owner, ref: i.id.uuidString,
                    words: i.stories.map { $0.title + " " + $0.text }.joined(separator: "\n"),
                    kind: "article", photo: i.cover?.file
                ) {
                    router.back(); store.drop(i)
                })
        }
    }
    private func copy(_ i: Article) {
        if !store.draft.isBlank, !replacing { replacing = true; return }
        // Posting opens first, and the article you're changing is the page on top of it.
        router.back(); store.editAgain(i); router.home(.make); router.go(.make)
    }
}

/// Prints an article to a PDF that anyone can open.
enum Press {
    @MainActor static func pdf(_ i: Article, store: Store, screen: Screen) -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "\((i.headline.isEmpty ? i.masthead : i.headline).filter { $0.isLetter || $0.isNumber || $0 == " " }.prefix(40)).pdf")
        let pages: [AnyView] = [AnyView(ArticleCover(issue: i))] + i.stories.map { AnyView(StoryView(story: $0)) }
        let r = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: screen.size))
        try? r.writePDF(to: url) { c in
            for p in pages {
                autoreleasepool {
                    let v = ImageRenderer(
                        content: p.environment(store).environment(\.screen, screen).environment(\.still, true)
                            .environment(\.colorScheme, .light));
                    v.scale = 2; v.isOpaque = true
                    guard let u = v.uiImage, let d = u.jpegData(compressionQuality: 0.8), let j = UIImage(data: d) else { return }
                    let b = CGRect(origin: .zero, size: u.size); c.beginPage(withBounds: b, pageInfo: [:]); j.draw(in: b)
                }
            }
        }
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

/// Each part of an article is a page. You feel it go over the first time you reach it.
private struct TurnsOver: ViewModifier {
    @State private var read = false
    func body(content: Content) -> some View {
        content.onScrollVisibilityChange(threshold: 0.2) { if $0, !read { read = true; Feel.play(.page) } }
    }
}
