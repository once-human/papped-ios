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
    /// The friend in it, by id, because two friends can have the same name and anybody can change theirs.
    var whoID: String?
    /// The same photo again, for somebody else who's in it.
    var extra: Bool?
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
        /// Your own id, so a missing key is noticed instead of quietly replaced.
        var me: String?
        /// The backup has been put back, or there was none. Until then nothing here may take its place.
        var whole: Bool?
        /// Whether photos go through the darkroom first. They don't unless you ask for it.
        var dark: Bool?
        /// Photos about to leave, names that weren't who they seemed, and what happened while you were away.
        var about: [UUID]?, notThem: [String]?, news: [News]?
        /// When each old photo was last brought back up, whether the example people stay, and who they made room for.
        var back: [String: Date]?, stay: Bool?, instead: String?
        /// Everybody you ever asked about a post. They can take it down, whatever happened to their name since.
        var asked: [String: [String]]?
        /// Who the server already knows you blocked, and when you last asked it what was taken down.
        var blockedThere: [String]?, takenAt: Double?
        /// Things friends took back, remembered in case the thing itself is still on its way.
        var withdrawn: [String]?
    }
    var data = Saved() { didSet { sorted = nil; byCloseness = nil; byPhoto = nil; save() } }
    /// "Add a friend" is open, which is as good as saying who you are.
    @ObservationIgnored var adding = false
    /// The feed, in both orders, and what was said under each photo. Worked out once, and again only when something changes.
    @ObservationIgnored var sorted: [Pap]?
    @ObservationIgnored var byCloseness: [Pap]?
    @ObservationIgnored var byPhoto: [UUID: [Remark]]?
    @ObservationIgnored private var shapes: [UUID: CGSize] = [:]
    /// There was no room to save something. The person is told, because anything after it could be lost.
    @ObservationIgnored var full = false { didSet { if full { noRoom = true } } }
    var noRoom = false
    /// Your key isn't on this iPhone yet. It's in your iCloud Keychain, and nothing is sent until it arrives.
    private(set) var keyless = false
    /// Letters on their way out this moment. Too late to change them, too early to know they arrived.
    @ObservationIgnored var leaving: Set<UUID> = []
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
    @ObservationIgnored private var saving = false
    @ObservationIgnored private let desk = DispatchQueue(label: "papped.save", qos: .userInitiated)
    @ObservationIgnored private(set) var identity = Identity()
    private var home: URL { dir.appending(path: "papped.json") }

    init() {
        switch Self.open(home) {
        case .new: loaded = true
        case .read(let s): data = s; loaded = true
        // It's there and it won't open. Nothing is written over it.
        case .shut: break
        }
        if !Camera.isTest { settleKey() }
        // Accounts from before this was written down have been backing up all along.
        if data.joined, data.phoned == true, data.whole == nil, data.me != nil { data.whole = true }
        hidePortrait()
        // Letters from older versions that nobody can read any more.
        data.mail = data.mail?.mapValues { $0.filter { $0.kind != .reply } }
        if data.joined { seed() }
    }
    /// Finds your key. If it should be here and isn't, that's said out loud: a new one would make you a stranger to your friends.
    @discardableResult func settleKey() -> Bool {
        switch Identity.look() {
        case .found(let i) where data.me == nil || data.me == i.id || !data.joined:
            identity = i; keyless = false; if data.joined { i.save(); data.me = i.id }
        case .none where data.me == nil || !data.joined:
            keyless = false; if data.joined { identity.save(); data.me = identity.id }
        default: keyless = true
        }
        return !keyless
    }
    /// Signing up. A key that's already in your iCloud Keychain is still you, so it's used instead of a new one.
    func startKey() {
        if !data.joined { _ = findKey() }; if !Camera.isTest { identity.save() }; data.me = identity.id
    }

    // MARK: Saving
    private enum Opened { case new, read(Saved), shut }
    private static func open(_ u: URL) -> Opened {
        guard FileManager.default.fileExists(atPath: u.path) else { return .new }
        guard let d = try? Data(contentsOf: u) else { return .shut }
        if let s = try? reader.decode(Saved.self, from: d) { return .read(s) }
        // One bad entry shouldn't cost you the rest. The original is kept, and everything that still opens is used.
        let copy = u.deletingLastPathComponent().appending(path: "papped-unreadable-\(Int(Date().timeIntervalSince1970)).json")
        guard (try? d.write(to: copy, options: .atomic)) != nil, let s = rescue(d) else { return .shut }; return .read(s)
    }
    /// Tries every part on its own, then every entry of the parts that don't open.
    static func rescue(_ d: Data) -> Saved? {
        guard let all = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let e = try? writer.encode(Saved()),
            var good = (try? JSONSerialization.jsonObject(with: e)) as? [String: Any]
        else { return nil }
        func opens(_ k: String, _ v: Any) -> Bool {
            var t = good; t[k] = v;
            return (try? JSONSerialization.data(withJSONObject: t)).flatMap { try? reader.decode(Saved.self, from: $0) } != nil
        }
        for (k, v) in all {
            if opens(k, v) {
                good[k] = v
            } else if let l = v as? [Any] {
                good[k] = l.filter { opens(k, [$0]) }
            } else if let m = v as? [String: Any] {
                let kept = m.compactMapValues { x -> Any? in
                    if opens(k, ["k": x]) { return x }; return (x as? [Any]).map { $0.filter { opens(k, ["k": [$0]]) } }
                }
                if opens(k, kept) { good[k] = kept }
            }
        }
        return (try? JSONSerialization.data(withJSONObject: good)).flatMap { try? reader.decode(Saved.self, from: $0) }
    }
    /// A number that isn't one can't stop everything else from being saved.
    static let writer: JSONEncoder = {
        let e = JSONEncoder();
        e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return e
    }()
    static let reader: JSONDecoder = {
        let d = JSONDecoder();
        d.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return d
    }()
    /// Changes come in bursts, so they're written together a moment later, and not on the thread that's drawing.
    private func save() {
        guard loaded, !saving else { return }; saving = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, saving else { return }; saving = false; let d = data, to = home
            desk.async { [weak self] in
                let ok = Self.write(d, to); DispatchQueue.main.async { self?.note(saved: ok) }
            }
        }
    }
    private static func write(_ s: Saved, _ to: URL) -> Bool {
        guard let d = try? writer.encode(s) else { return false }; return (try? d.write(to: to, options: .atomic)) != nil
    }
    private func note(saved ok: Bool) { if full == ok { full = !ok } }
    /// Writes it now: before you leave, and before telling a friend that something arrived.
    @discardableResult func flush() -> Bool {
        guard loaded else { return false }; saving = false; let d = data, to = home, ok = desk.sync { Self.write(d, to) }
        note(saved: ok); return ok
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
        data.examples = false; data.stay = nil; dropCast()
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
    /// How many different people you've photographed. Yourself, and frames with nobody named, don't count.
    var caught: Int {
        Set(
            sheet.filter { $0.example != true && ![Event.night, data.name, Self.nobody, "You", ""].contains($0.who) }.map {
                $0.whoID ?? $0.who
            }
        ).count
    }
    /// What a photo says when nobody has been named on it.
    static let nobody = "Someone"
    func times(_ name: String) -> Int { sheet.filter { $0.who == name }.count }

    func keep(_ u: UIImage, _ id: UUID) { cache.setObject(u, forKey: (id.uuidString + ".jpg") as NSString) }
    func image(_ id: UUID) -> UIImage? {
        let f = id.uuidString + ".jpg"
        if let i = cache.object(forKey: f as NSString) { return i }
        guard let i = UIImage(contentsOfFile: dir.appending(path: f).path) else { return nil }
        cache.setObject(i, forKey: f as NSString); return i
    }
    /// How big a photo is, read from the front of the file without opening the rest.
    func shape(_ id: UUID) -> CGSize? {
        if let s = shapes[id] { return s }
        guard let s = CGImageSourceCreateWithURL(dir.appending(path: id.uuidString + ".jpg") as CFURL, nil),
            let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any], let w = p[kCGImagePropertyPixelWidth] as? CGFloat,
            let h = p[kCGImagePropertyPixelHeight] as? CGFloat
        else { return nil }
        let z = CGSize(width: w, height: h); shapes[id] = z; return z
    }
    /// The one that's already open, if there is one.
    func ready(_ id: UUID, small: Bool) -> UIImage? {
        cache.object(forKey: (small ? "t" + id.uuidString : id.uuidString + ".jpg") as NSString)
    }
    /// Opens a photo without holding anything up.
    func load(_ id: UUID, small: Bool) async -> UIImage? {
        if let u = ready(id, small: small) { return u }
        return await Task.detached(priority: .userInitiated) { [self] in
            if small { return thumb(id) }
            guard let u = UIImage(contentsOfFile: dir.appending(path: id.uuidString + ".jpg").path)?.preparingForDisplay() else {
                return nil
            }
            cache.setObject(u, forKey: (id.uuidString + ".jpg") as NSString); return u
        }.value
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
    func add(
        _ image: UIImage, who: String, whoID: String? = nil, by: String, ofMe: Bool, date: Date = Date(), example: Bool? = nil,
        event: String? = nil, jpeg: Data? = nil
    ) -> Shot? {
        var s = Shot(who: who, by: by, date: date, ofMe: ofMe, example: example, event: event); s.whoID = whoID
        guard let d = jpeg ?? image.jpegData(compressionQuality: 0.88),
            (try? d.write(to: dir.appending(path: s.file), options: .atomic)) != nil
        else { full = true; return nil }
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
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        where f.lastPathComponent.hasPrefix("papped-unreadable") { try? FileManager.default.removeItem(at: f) }
        if !Camera.isTest { Identity.forget() }; identity = Identity(); keyless = false; flush()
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
    func restore(_ s: Saved) {
        var s = s; s.me = identity.id
        // Photos taken while only looking around come along.
        let have = Set(s.shots.map(\.id)); s.shots += data.shots.filter { $0.example != true && !have.contains($0.id) }
        data = s; flush()
    }
    /// A new name goes on what you've already done, too. Otherwise you'd count as somebody you photographed.
    func rename(_ new: String) {
        let n = String(new.trimmed.prefix(24)), old = data.name; guard !n.isEmpty, n != old else { return }; var d = data
        for i in d.shots.indices {
            if d.shots[i].who == old, d.shots[i].whoID == nil { d.shots[i].who = n }
            if d.shots[i].by == old, !d.shots[i].ofMe { d.shots[i].by = n }
        }
        for i in (d.own ?? []).indices { d.own?[i].who = n }
        d.name = n; data = d
    }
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
        // Asked for even when it isn't needed, so the screen knows to look again when anything changes.
        let on = examples; _ = data.night; if let sorted { return sorted }; let all = gather(on); sorted = all; return all
    }
    private func gather(_ examples: Bool) -> [Pap] {
        let mine = ofMe.map { Pap(id: $0.id, who: data.name, by: $0.by, byID: $0.from, date: $0.date, file: $0.id) }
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

    /// Throws away what's been finished with: shared files from an earlier day, and anything tests left on this phone.
    static func sweep() {
        let t = FileManager.default.temporaryDirectory, test = Camera.isTest, now = Date.now
        Task.detached(priority: .background) {
            let m = FileManager.default, day = now.addingTimeInterval(-86400)
            for f in (try? m.contentsOfDirectory(at: t, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
                let made = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                // A test only throws away the ones before it.
                let old = f.lastPathComponent.hasPrefix("test-") ? !test || made < now.addingTimeInterval(-600) : made < day
                if old { try? m.removeItem(at: f) }
            }
            guard !test else { return }
            for n in ["tour", "film", "bar.txt"] { try? m.removeItem(at: URL.documentsDirectory.appending(path: n)) }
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
        var i = draft; let old = i.replaces.flatMap(issue); i.replaces = nil; i.id = UUID(); i.date = Date(); i.owner = data.name;
        i.pappedBy = pappedBy; i.caught = caught
        i.masthead = i.masthead.trimmed.isEmpty ? "Papped" : i.masthead.trimmed
        var d = data; d.issues = issues + [i]; d.draft = nil
        for f in friends { d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .issue, ref: i.id)]]) { $0 + $1 } }
        // The new one is out, so the one it was made from can go.
        data = d; if let old, !old.isExample, old.ownerID.isEmpty { drop(old) }; return i
    }
    /// The old one stays up until the new one is out.
    func editAgain(_ i: Article) {
        var c = i; c.id = UUID(); c.isExample = false; c.owner = ""; c.replaces = i.isExample ? nil : i.id; draft = c
    }
    func drop(_ i: Article) {
        var d = data; d.issues = issues.filter { $0.id != i.id }; d.mail = d.mail?.mapValues { $0.filter { $0.ref != i.id } }
        if i.ownerID.isEmpty, !i.isExample {
            for f in friends { d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .gone, ref: i.id)]]) { $0 + $1 } }
        }
        data = d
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
        d.pending?.removeAll { $0.id == id }; data = d; sendCastHome(for: name)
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
        data.shots.filter { $0.ofMe && $0.example != true && ($0.from ?? friend(named: $0.by)?.id) == f.id }.forEach(remove)
        unfriend(f); if !isBlocked(f.id) { data.blocked = blocked + [f] }
    }
    func unblock(_ f: Friend) { data.blocked = blocked.filter { $0.id != f.id } }
    /// Keeps its own copy of the photo, because the reported one is about to go.
    func file(_ r: Report, photo: UUID? = nil) {
        var r = r; let f = photo ?? UUID(uuidString: r.ref).map { pap($0)?.file ?? $0 }
        if let f, let d = raw(f) { let c = UUID(); if write(d, c) { r.photo = c }; r.blob = data.blobs?[f.uuidString] }
        data.reports = (data.reports ?? []) + [r]
    }
    func look(_ n: String, _ on: Bool) { data.lookouts = lookouts.filter { $0 != n } + (on ? [n] : []) }
    func shots(of n: String) -> [Shot] { printed.filter { $0.who == n } }
    /// The one friend with this name. With two of them it's nobody, because guessing sends a photo to the wrong person.
    func friend(named n: String) -> Friend? { let f = friends.filter { $0.name == n }; return f.count == 1 ? f[0] : nil }
    func isOf(_ s: Shot, _ f: Friend) -> Bool { s.whoID.map { $0 == f.id } ?? (friend(named: s.who)?.id == f.id) }
    func shots(of f: Friend) -> [Shot] { printed.filter { isOf($0, f) } }
    func has(_ file: UUID) -> Bool { FileManager.default.fileExists(atPath: dir.appending(path: file.uuidString + ".jpg").path) }
}

extension Date {
    /// "9.41 pm", or "21.41" for people whose phone says it that way. The same everywhere in the app.
    var clock: String {
        formatted(date: .omitted, time: .shortened).replacingOccurrences(of: ":", with: ".").replacingOccurrences(of: "\u{202F}", with: " ")
            .lowercased()
    }
    /// "last night, 11.40 pm"
    var spoken: String {
        let c = Calendar.current, h = c.component(.hour, from: self)
        if c.isDateInToday(self) {
            // Two in the morning is still last night.
            return (h < 5 ? "last night, " : h < 12 ? "this morning, " : h < 18 ? "this afternoon, " : "tonight, ") + clock
        }
        if c.isDateInYesterday(self) { return (h >= 18 ? "last night, " : "yesterday, ") + clock }
        let far = -timeIntervalSinceNow > 300 * 86400
        return (far ? formatted(.dateTime.day().month(.wide).year()) : formatted(.dateTime.weekday(.wide).day().month(.wide))) + ", "
            + clock
    }
}
