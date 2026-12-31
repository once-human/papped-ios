import SwiftUI

/// Someone you added, who added you back. The card is how their phone proves it's really them.
struct Friend: Codable, Identifiable, Hashable {
    var id: String; var name: String; var since = Date(); var card: Data?
    /// What their own phone last told yours, sealed.
    var username: String?, portrait: UUID?, papped: Int?, caught: Int?, faced: Date?
    /// Their moving picture.
    var flip: Flip?
    /// They said friends' phones may suggest them when they're in a photo.
    var find: Bool?
    /// What they're up to right now, and the photo across the top of their profile.
    var now: Now?, cover: UUID?
    /// Every picture of them kept here.
    var faces: [UUID] { [portrait, flip?.cut, flip?.room, now?.file, cover].compactMap { $0 } }
}

/// A sealed parcel for someone else, looked after on this phone until you next see them.
struct Held: Codable, Hashable { var letter: UUID; var to: String; var from: String; var date = Date() }

/// A photo taken in the app, by you or of you. It moves from roll to sheet to printed.
struct Shot: Codable, Identifiable, Hashable {
    enum Stage: String, Codable { case roll, sheet, printed }
    var id = UUID()
    var who: String
    var by: String
    var date = Date()
    var stage: Stage = .roll
    var ofMe = false
    var note: String?
    var example: Bool?
    /// The event it was taken at, if there was one.
    var event: String?
    /// The friend who carried it to you, if it didn't come straight from the photographer.
    var via: String?
    /// Who took it, and their signature for it, so it can count towards "Papped by".
    var from: String?, sig: Data?
    var file: String { id.uuidString + ".jpg" }
}

/// Anything that can be shown as a print.
struct Print: Identifiable, Hashable {
    var id: String
    var asset: String?
    var file: UUID?
    var shot: Shot?
    var caption = ""
    var back = ""
    var by = ""
    var focus: UnitPoint = .center
    var zoom: CGFloat = 1
}
extension Pic {
    func print(_ n: Int = 0) -> Print {
        Print(id: "\(key)-\(n)", asset: asset, file: file, caption: caption, back: caption, by: by, focus: .init(x: x, y: y), zoom: zoom)
    }
}

/// Everything that is saved: one JSON file, and one JPEG for each photo.
@Observable final class Store {
    struct Saved: Codable {
        var name = "", crew: [String] = [], shots: [Shot] = [], joined = false
        // Added later, so optional: older saves still open.
        var friends: [Friend]?, lookouts: [String]?, issues: [Article]?, draft: Article?, mail: [String: [Letter]]?, seeded: Bool?,
            examples: Bool?,
            top: UUID?, adult: Bool?, blocked: [Friend]?, reports: [Report]?, night: Date?, posts: [Post]?, gone: [String]?
        /// The feed: friends' photos.
        var paps: [Pap]?
        /// Carrying: what you hold for others, who holds yours, proof to pass back, and what you've already had.
        var held: [Held]?, taken: [String: [String]]?, receipts: [String: [Receipt]]?, seen: [UUID]?
        /// You: the name people find you by, your live photo and when it was taken, and whether your number is proven.
        var username: String?, portrait: UUID?, faced: Date?, phoned: Bool?, flip: Flip?, find: Bool?
        /// Other pictures you've kept, and messages taken back before they got here.
        var flips: [Flip]?, unsent: [UUID]?
        /// Emoji you've reached for, and whether to keep quiet about being in a chat.
        var marks: [String]?, shy: Bool?
        /// Stickers you made, and whether the example people have been.
        var stickers: [Flip]?, cast: Bool?, cuts: Int?, answered: Bool?
        /// What you've posted, what people said, and your chats.
        var own: [Pap]?, remarks: [Remark]?, chats: [String: [Message]]?, read: [String: Date]?
        /// Names: who's asking, what you claimed first, who may count towards "Papped by", and who wants a post gone.
        var asks: [Ask]?, claims: [UUID]?, credits: [String: Data]?, pleas: [String: [String]]?
        /// The server: people you've asked, letters already left there, locked photos, which are yours, and which to remove.
        var pending: [Pending]?, posted: [String: Date]?, blobs: [String: Blob]?, lent: [String]?, trash: [String]?, counted: [String]?
        /// "Right now", the ones you've read, your cover photo, who's kept at the top, and what Home has opened with lately.
        var now: Now?, heard: [UUID]?, cover: UUID?, pins: [String]?, fronts: [UUID]?
        /// Settings. Missing means the default.
        var strangers: Bool?, noTags: Bool?, newest: Bool?, noNow: Bool?, noNights: Bool?, printed: Bool?, stillFaces: Bool?,
            quietScroll: Bool?,
            paper: Int?, feel: Int?, stuckOnce: Bool?
        var quick: Bool?, copies: Bool?, hidden: Bool?, mono: Bool?, flash: Bool?, carries: Bool?
    }
    var data = Saved() { didSet { save() } }
    /// Friends who have your chat open. Never saved.
    var present: [String: Presence] = [:]
    /// Tells a friend you're in their chat, however they can be reached.
    @ObservationIgnored var tell: ((String, Bool) -> Void)?
    /// A roll goes into the darkroom at most this many frames at a time. There is no limit on taking them.
    static let perRoll = 36
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()
    @ObservationIgnored let dir: URL = {
        guard Camera.isTest else { return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
        let t = FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: t, withIntermediateDirectories: true); return t
    }()
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private(set) var identity = Camera.isTest ? Identity() : Identity.saved() ?? Identity()

    init() {
        let url = dir.appending(path: "papped.json")
        if let d = try? Data(contentsOf: url) {
            if let s = try? JSONDecoder().decode(Saved.self, from: d) {
                data = s
            } else {
                try? d.write(to: dir.appending(path: "papped-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
            }
        }
        loaded = true
        // Existing accounts move their key to iCloud Keychain. New ones wait until sign-up, in case an old key is still on its way.
        if data.joined, !Camera.isTest { identity.save() }
        // Letters from older versions that nobody can read any more.
        data.mail = data.mail?.mapValues { $0.filter { $0.kind != .reply } }
        if data.joined { seed() }
    }
    private func save() {
        guard loaded, let d = try? JSONEncoder().encode(data) else { return }
        try? d.write(to: dir.appending(path: "papped.json"), options: .atomic)
    }
    /// One example photo of you, waiting in the darkroom, so there's something to develop on day one.
    func seed() {
        guard data.seeded != true else { return }
        data.seeded = true
        let night = Calendar.current.date(bySettingHour: 23, minute: 40, second: 0, of: Date().addingTimeInterval(-86400)) ?? Date()
        if let i = UIImage(named: "shore") { _ = add(i, who: data.name, by: "Aisha", ofMe: true, date: night, example: true) }
    }
    var examples: Bool { data.examples ?? true }
    func dropExamples() {
        data.shots.filter { $0.example == true }.forEach(remove)
        data.examples = false; dropCast()
    }

    // MARK: Photos
    var roll: [Shot] { data.shots.filter { $0.stage == .roll && !$0.ofMe } }
    var sheet: [Shot] { data.shots.filter { $0.stage != .roll && !$0.ofMe } }
    var printed: [Shot] { data.shots.filter { $0.stage == .printed && !$0.ofMe }.reversed() }
    var waiting: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .roll } }
    var ofMe: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .printed }.reversed() }
    /// The photo on the front of your profile: the one you chose, or the latest.
    var top: Shot? { ofMe.first { $0.id == data.top } ?? ofMe.first }
    /// How many different people have posted or taken a photo of you that you said yes to.
    var pappedBy: Int {
        let named = Set(ofMe.filter { $0.example != true }.map { s in s.from ?? friends.first { $0.name == s.by }?.id ?? s.by })
        return named.union((data.credits ?? [:]).keys).count
    }
    var caught: Int { Set(sheet.map(\.who).filter { $0 != Event.night && $0 != data.name }).count }
    func times(_ name: String) -> Int { sheet.filter { $0.who == name }.count }

    func keep(_ u: UIImage, _ id: UUID) { cache.setObject(u, forKey: (id.uuidString + ".jpg") as NSString) }
    func image(_ id: UUID) -> UIImage? {
        let f = id.uuidString + ".jpg"
        if let i = cache.object(forKey: f as NSString) { return i }
        guard let i = UIImage(contentsOfFile: dir.appending(path: f).path) else { return nil }
        cache.setObject(i, forKey: f as NSString); return i
    }
    /// Small enough to show a hundred at once.
    func thumb(_ id: UUID) -> UIImage? {
        let k = "t" + id.uuidString
        if let i = cache.object(forKey: k as NSString) { return i }
        guard let s = CGImageSourceCreateWithURL(dir.appending(path: id.uuidString + ".jpg") as CFURL, nil),
            let c = CGImageSourceCreateThumbnailAtIndex(
                s, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 640,
                    kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
        else { return image(id) }
        let i = UIImage(cgImage: c); cache.setObject(i, forKey: k as NSString); return i
    }
    /// How much room Papped takes up on this phone.
    var size: String {
        let f = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return Int64(f.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }.reduce(0, +)).formatted(
            .byteCount(style: .file))
    }
    func add(_ image: UIImage, who: String, by: String, ofMe: Bool, date: Date = Date(), example: Bool? = nil, event: String? = nil)
        -> Shot?
    {
        let s = Shot(who: who, by: by, date: date, ofMe: ofMe, example: example, event: event)
        guard let d = image.jpegData(compressionQuality: 0.88), (try? d.write(to: dir.appending(path: s.file), options: .atomic)) != nil
        else { return nil }
        cache.setObject(image, forKey: s.file as NSString)
        data.shots.append(s); return s
    }
    func set(_ ids: Set<UUID>, _ stage: Shot.Stage) {
        let was = pappedBy; defer { if pappedBy != was { announce() } }
        var d = data; for i in d.shots.indices where ids.contains(d.shots[i].id) { d.shots[i].stage = stage }
        // Keeping a photo of yourself is what posts it: your friends get it too.
        if stage == .printed {
            for s in d.shots where ids.contains(s.id) && s.ofMe {
                if let f = s.from, let x = s.sig { d.credits = (d.credits ?? [:]).merging([f: x]) { $1 } }
            }
            let mine = d.shots.filter { ids.contains($0.id) && $0.ofMe && $0.example != true }.map { Letter(kind: .pap, ref: $0.id) }
            if !mine.isEmpty { for f in friends { d.mail = (d.mail ?? [:]).merging([f.id: mine]) { $0 + $1 } } }
        }
        data = d
    }
    func note(_ id: UUID, _ text: String) {
        if let i = data.shots.firstIndex(where: { $0.id == id }) { data.shots[i].note = text.isEmpty ? nil : text }
    }
    func remove(_ s: Shot) {
        var d = data
        d.shots.removeAll { $0.id == s.id }; d.posts?.removeAll { $0.shot == s.id }
        if var i = d.draft {
            if i.cover?.file == s.id { i.cover = nil }; for k in i.stories.indices { i.stories[k].pics.removeAll { $0.file == s.id } };
            d.draft = i
        }
        d.mail = d.mail?.mapValues { $0.filter { $0.ref != s.id } };
        data = d
        // Friends who already have it lose it too.
        if s.ofMe, s.stage == .printed, s.example != true { for f in friends { post([Letter(kind: .gone, ref: s.id)], to: f.id) } }
        // A photo that's already in a published issue stays in that issue.
        if !issues.contains(where: { $0.pics.contains { $0.file == s.id } }) { scrap(s.id) }
    }
    func erase(_ id: UUID) {
        cache.removeObject(forKey: ("t" + id.uuidString) as NSString); cache.removeObject(forKey: (id.uuidString + ".jpg") as NSString);
        try? FileManager.default.removeItem(at: dir.appending(path: id.uuidString + ".jpg"))
    }
    /// The files of every picture of yours, the one showing and the ones you kept.
    var myFaces: [UUID?] { ([data.flip].compactMap { $0 } + (data.flips ?? []) + stickers).flatMap { [$0.cut, $0.room] } }
    func startOver() {
        let files = Set(
            data.shots.map(\.id) + issues.flatMap { $0.pics.compactMap(\.file) } + ((data.paps ?? []) + (data.own ?? [])).flatMap(\.files)
                + friends.flatMap(\.faces) + (data.remarks ?? []).compactMap(\.art?.file)
                + ([data.portrait, data.now?.file, data.cover] + myFaces).compactMap { $0 } + (data.chats ?? [:]).keys.flatMap(chatFiles))
        data = Saved(); files.forEach(erase); try? FileManager.default.removeItem(at: safe)
        if !Camera.isTest { Identity.forget() }; identity = Identity()
    }
    /// A key that arrived from your iCloud Keychain, before you've signed up here.
    func findKey() -> Bool {
        guard !data.joined, !Camera.isTest, let i = Identity.saved() else { return false }
        identity = i; return true
    }
    #if DEBUG
        func adopt(_ i: Identity) { identity = i }
    #endif
    /// Puts a backup in place of what's here.
    func restore(_ s: Saved) { data = s }
    func print(_ s: Shot) -> Print {
        Print(id: s.id.uuidString, file: s.id, shot: s, caption: s.ofMe ? "\(s.who), by \(s.by)" : s.who, back: s.note ?? "", by: s.by)
    }
    func pic(_ s: Shot) -> Pic { Pic(file: s.id, caption: s.ofMe ? "\(s.who), by \(s.by)" : s.who, by: s.by) }

    // MARK: Events
    /// The example events, with your own photos in them and anything you've removed taken out.
    var events: [Event] {
        guard examples, let night = data.night else { return [] }
        return Event.examples(night: night).map { e in
            var e = e; let gone = Set(data.gone ?? [])
            let mine = posts(at: e.id).compactMap { p in data.shots.first { $0.id == p.shot } }.map { s in
                Frame(id: s.id.uuidString, pic: pic(s), at: min(e.end, max(e.start, s.date)), by: data.name, shot: s.id)
            }
            e.frames = (e.frames.filter { !gone.contains($0.id) } + mine).sorted { $0.at < $1.at }; return e
        }
    }
    func event(_ id: String) -> Event? { events.first { $0.id == id } }
    /// Keeps the example night going: once it's over, tonight becomes the night.
    func setNight() {
        guard data.night.map({ Date().timeIntervalSince($0) > 4.4 * 3600 }) ?? true else { return }
        // A new example night starts empty. Your photos stay yours, they just aren't from this one.
        var d = data; d.posts = nil; d.gone = nil
        for i in d.shots.indices { d.shots[i].event = nil }
        d.night = Date(timeIntervalSince1970: ((Date().timeIntervalSince1970 - 140 * 60) / 300).rounded() * 300); data = d
    }
    func shots(at event: String) -> [Shot] { data.shots.filter { $0.event == event && !$0.ofMe }.reversed() }
    func posts(at event: String) -> [Post] { (data.posts ?? []).filter { $0.event == event } }
    func isPosted(_ shot: UUID, at event: String) -> Bool { posts(at: event).contains { $0.shot == shot } }
    func post(_ shot: UUID, to event: String) {
        guard posts(at: event).count < Event.limit, !isPosted(shot, at: event) else { return }
        data.posts = (data.posts ?? []) + [Post(shot: shot, event: event)]
    }
    func unpost(_ shot: UUID, from event: String) { data.posts?.removeAll { $0.shot == shot && $0.event == event } }
    func hide(_ frame: String) { data.gone = (data.gone ?? []) + [frame] }

    // MARK: Feed
    /// Photos your friends kept of themselves, and yours, newest first.
    var feed: [Pap] {
        let mine = ofMe.map { Pap(id: $0.id, who: data.name, by: $0.by, date: $0.date, file: $0.id) }
        return (mine + (data.own ?? []) + (data.paps ?? []) + (examples && data.cast != true ? Pap.examples(data.night ?? Date()) : []))
            .sorted {
                $0.date > $1.date
            }
    }
    /// What the widget shows: friends, never you. Real photos push the examples out.
    var tray: [WidgetShelf.Item] {
        guard data.joined else { return [] }
        let f = feed.filter { !isMine($0) }, real = f.filter { $0.asset == nil }
        return (real.isEmpty ? f : real).prefix(WidgetShelf.most).map {
            WidgetShelf.Item(id: $0.id, who: $0.who, by: $0.by, date: $0.date, x: $0.x ?? 0.5, y: $0.y ?? 0.4)
        }
    }
    func isMine(_ p: Pap) -> Bool { p.owner.isEmpty && p.asset == nil }
    /// The post Home opens on. It's a different one every time: whatever you haven't been shown yet, newest first, and after that the one
    /// you saw longest ago.
    func nextFront() -> UUID? {
        let old = data.fronts ?? [], week = Date.now.addingTimeInterval(-7 * 86400)
        let all = feed.filter { !isMine($0) }, new = all.filter { $0.date > week },
            pick = (new.count > 2 ? new : Array(all.prefix(8))).prefix(24)
        let p =
            pick.first { !old.contains($0.id) } ?? pick.min { (old.lastIndex(of: $0.id) ?? 0) < (old.lastIndex(of: $1.id) ?? 0) }
            ?? feed.first
        if let p { data.fronts = Array((old.filter { $0 != p.id } + [p.id]).suffix(60)) }; return p?.id
    }
    func hidePap(_ p: Pap) {
        clear { $0.pap == p.id }; var d = data; d.paps?.removeAll { $0.id == p.id }; d.asks?.removeAll { $0.pap == p.id }
        data = d; p.files.forEach(scrap)
    }

    /// Clears up after tests on this phone. They keep everything in folders of their own.
    static func sweep() {
        guard !Camera.isTest else { return }; let t = FileManager.default.temporaryDirectory
        Task.detached(priority: .background) {
            for f in (try? FileManager.default.contentsOfDirectory(at: t, includingPropertiesForKeys: nil)) ?? []
            where f.lastPathComponent.hasPrefix("test-") {
                try? FileManager.default.removeItem(at: f)
            }
        }
    }

    // MARK: Articles
    var issues: [Article] { data.issues ?? [] }
    var mine: [Article] { issues.filter { $0.ownerID.isEmpty }.sorted { $0.date > $1.date } }
    var theirs: [Article] { issues.filter { !$0.ownerID.isEmpty }.sorted { $0.date > $1.date } }
    var stand: [Article] { issues.sorted { $0.date > $1.date } + (examples && data.cast != true ? [.example] : []) }
    func issue(_ id: UUID) -> Article? { stand.first { $0.id == id } ?? (id == Article.example.id ? .example : nil) }
    var draft: Article {
        get { data.draft ?? Article() }
        set { data.draft = newValue }
    }

    /// Start an article, or add to the one you're writing.
    func addToDraft(_ ids: Set<UUID>) {
        let new = data.shots.filter { ids.contains($0.id) }.map(pic); guard !new.isEmpty else { return }
        var d = draft
        if d.cover == nil { d.cover = new[0] }
        if let i = d.stories.firstIndex(where: { $0.kind == .prints }) {
            d.stories[i].pics += new.filter { n in !d.stories[i].pics.contains { $0.key == n.key } }
        } else {
            d.stories.append(Story(kind: .prints, title: "Caught", pics: new))
        }
        draft = d
    }
    func publish() -> Article {
        var i = draft; i.id = UUID(); i.date = Date(); i.owner = data.name;
        i.pappedBy = pappedBy; i.caught = caught
        i.masthead = i.masthead.trimmed.isEmpty ? "Papped" : i.masthead.trimmed
        var d = data; d.issues = issues + [i]; d.draft = nil
        for f in friends { d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .issue, ref: i.id)]]) { $0 + $1 } }
        data = d; return i
    }
    func editAgain(_ i: Article) {
        var c = i; c.id = UUID(); c.isExample = false; c.owner = ""; draft = c; if !i.isExample { drop(i) }
    }
    func drop(_ i: Article) {
        var d = data; d.issues = issues.filter { $0.id != i.id }; d.mail = d.mail?.mapValues { $0.filter { $0.ref != i.id } }; data = d
        let used = Set(issues.flatMap(\.pics).compactMap(\.file) + draft.pics.compactMap(\.file) + data.shots.map(\.id))
        i.pics.compactMap(\.file).filter { !used.contains($0) }.forEach(erase)
    }

    // MARK: People
    var friends: [Friend] { data.friends ?? [] }
    var lookouts: [String] { data.lookouts ?? [] }
    /// Everyone you might point a camera at.
    var names: [String] { data.crew + friends.map(\.name).filter { !data.crew.contains($0) } }
    func isFriend(_ id: String) -> Bool { friends.contains { $0.id == id } }
    /// Add someone whose phone has just proved who it is. They get your profile, your latest photos and your latest article straight away.
    func befriend(_ card: Data, _ name: String) {
        let id = Identity.id(of: card); guard !isFriend(id), !isBlocked(id) else { return }
        var d = data
        // Friends added before phones had keys keep their place, and get a proper id the next time you meet.
        if let i = d.friends?.firstIndex(where: { $0.card == nil && $0.name == name }), let old = d.friends?[i].id {
            d.friends?[i].id = id; d.friends?[i].card = card; let post = d.mail?[old]; d.mail?[old] = nil; d.mail?[id] = post
            for k in (d.issues ?? []).indices where d.issues?[k].ownerID == old { d.issues?[k].ownerID = id }
        } else {
            d.friends = friends + [Friend(id: id, name: name, card: card)]
            let hello =
                [Letter(kind: .me, ref: UUID(), text: "faces")]
                + (own.prefix(6).map(\.id) + ofMe.filter { $0.example != true }.prefix(6).map(\.id)).map { Letter(kind: .pap, ref: $0) }
                + (mine.first.map { [Letter(kind: .issue, ref: $0.id)] } ?? [])
            if !hello.isEmpty { d.mail = (d.mail ?? [:]).merging([id: hello]) { $0 + $1 } }
        }
        d.pending?.removeAll { $0.id == id }; data = d
    }
    func unfriend(_ f: Friend) {
        theirs.filter { $0.ownerID == f.id }.forEach(drop); (data.paps ?? []).filter { $0.owner == f.id }.forEach(hidePap)
        (data.held ?? []).filter { $0.to == f.id || $0.from == f.id }.forEach { letGo($0.letter) }
        var d = data; d.friends = friends.filter { $0.id != f.id }; d.mail?[f.id] = nil; d.receipts?[f.id] = nil; d.chats?[f.id] = nil;
        d.asks?.removeAll { $0.from == f.id }
        f.faces.forEach(erase); chatFiles(f.id).forEach(erase)
        for i in (d.own ?? []).indices { d.own?[i].tags?.removeAll { $0.id == f.id } }
        data = d
    }
    // MARK: Safety
    var blocked: [Friend] { data.blocked ?? [] }
    func isBlocked(_ id: String) -> Bool { blocked.contains { $0.id == id } }
    func block(_ f: Friend) {
        data.shots.filter { $0.ofMe && $0.by == f.name && $0.example != true }.forEach(remove)
        unfriend(f); if !isBlocked(f.id) { data.blocked = blocked + [f] }
    }
    func unblock(_ f: Friend) { data.blocked = blocked.filter { $0.id != f.id } }
    /// Keeps its own copy of the photo, because the reported one is about to go.
    func file(_ r: Report) {
        var r = r
        if let f = UUID(uuidString: r.ref), let d = raw(pap(f)?.file ?? f) { let c = UUID(); if write(d, c) { r.photo = c } }
        data.reports = (data.reports ?? []) + [r]
    }
    func look(_ n: String, _ on: Bool) { data.lookouts = lookouts.filter { $0 != n } + (on ? [n] : []) }
    func shots(of n: String) -> [Shot] { printed.filter { $0.who == n } }
}

extension Date {
    /// "last night, 11.40"
    var spoken: String {
        let c = Calendar.current,
            t = formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).replacingOccurrences(of: ":", with: "."),
            h = c.component(.hour, from: self)
        if c.isDateInToday(self) { return (h < 12 ? "this morning, " : h < 18 ? "this afternoon, " : "tonight, ") + t }
        if c.isDateInYesterday(self) { return (h >= 18 ? "last night, " : "yesterday, ") + t }
        return formatted(.dateTime.weekday(.wide).day().month(.wide)) + ", " + t
    }
}
