import SwiftUI

/// Someone you added while standing next to them.
struct Friend: Codable, Identifiable, Hashable { var id: String; var name: String; var since = Date() }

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
    /// Where it was taken. Only kept for photos taken at a real event.
    var lat: Double?
    var lon: Double?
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
        var me: String?, friends: [Friend]?, outbox: [String: [UUID]]?, lookouts: [String]?, ads: [String]?
        var issues: [Issue]?, draft: Issue?, myAds: [Ad]?, answered: [String: String]?, mail: [String: [Letter]]?, seeded: Bool?,
            examples: Bool?, sunday: Bool?, top: UUID?, adult: Bool?, blocked: [Friend]?, reports: [Report]?, night: Date?, posts: [Post]?,
            gone: [String]?, collected: [String]?
        /// Settings. Missing means the default.
        var quick: Bool?, copies: Bool?, hidden: Bool?, mono: Bool?, flash: Bool?, pressDay: Int?, pressHour: Int?
    }
    var data = Saved() { didSet { save() } }
    /// A roll goes into the darkroom at most this many frames at a time. There is no limit on taking them.
    static let perRoll = 36
    /// Real events, from the server.
    var live: [Event] = []
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()
    @ObservationIgnored private let dir: URL = {
        guard Camera.isTest else { return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
        let t = FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: t, withIntermediateDirectories: true); return t
    }()
    @ObservationIgnored private var loaded = false

    init() {
        let url = dir.appending(path: "papped.json")
        if let d = try? Data(contentsOf: url) {
            if let s = try? JSONDecoder().decode(Saved.self, from: d) {
                data = s
            } else {
                try? d.write(to: dir.appending(path: "papped-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
            }
        }
        var d = data
        if d.me == nil { d.me = UUID().uuidString }
        if let old = d.ads { d.myAds = (d.myAds ?? []) + old.map { Ad(text: $0) }; d.ads = nil }
        if let old = d.outbox { d.mail = old.mapValues { $0.map { Letter(kind: .photo, ref: $0) } }; d.outbox = nil }
        data = d; loaded = true; save()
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
        data.examples = false
    }

    // MARK: Photos
    var roll: [Shot] { data.shots.filter { $0.stage == .roll && !$0.ofMe } }
    var sheet: [Shot] { data.shots.filter { $0.stage != .roll && !$0.ofMe } }
    var printed: [Shot] { data.shots.filter { $0.stage == .printed && !$0.ofMe }.reversed() }
    var waiting: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .roll } }
    var ofMe: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .printed }.reversed() }
    /// The photo on the front of your profile: the one you chose, or the latest.
    var top: Shot? { ofMe.first { $0.id == data.top } ?? ofMe.first }
    /// The only number that matters: how many different people have caught you, in person.
    var pappedBy: Int { Set(ofMe.filter { $0.example != true }.map(\.by)).count }
    var caught: Int { Set(sheet.map(\.who).filter { $0 != Event.night }).count }
    func times(_ name: String) -> Int { sheet.filter { $0.who == name }.count }

    func image(_ id: UUID) -> UIImage? {
        let f = id.uuidString + ".jpg"
        if let i = cache.object(forKey: f as NSString) { return i }
        guard let i = UIImage(contentsOfFile: dir.appending(path: f).path) ?? UIImage(contentsOfFile: Self.shelf.appending(path: f).path)
        else { return nil }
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
        var d = data; for i in d.shots.indices where ids.contains(d.shots[i].id) { d.shots[i].stage = stage }; data = d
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
        d.mail = d.mail?.mapValues { $0.filter { $0.ref != s.id } }
        data = d
        // A photo that's already in a published issue stays in that issue.
        if !issues.contains(where: { $0.pics.contains { $0.file == s.id } }) { erase(s.id) }
    }
    private func erase(_ id: UUID) {
        cache.removeObject(forKey: ("t" + id.uuidString) as NSString); cache.removeObject(forKey: (id.uuidString + ".jpg") as NSString);
        try? FileManager.default.removeItem(at: dir.appending(path: id.uuidString + ".jpg"))
    }
    func startOver() {
        let files = Set(data.shots.map(\.id) + issues.flatMap { $0.pics.compactMap(\.file) }); let me = data.me
        data = Saved(me: me); files.forEach(erase)
    }
    func print(_ s: Shot) -> Print {
        Print(id: s.id.uuidString, file: s.id, shot: s, caption: s.ofMe ? "\(s.who), by \(s.by)" : s.who, back: s.note ?? "", by: s.by)
    }
    func pic(_ s: Shot) -> Pic { Pic(file: s.id, caption: s.ofMe ? "\(s.who), by \(s.by)" : s.who, by: s.by) }

    // MARK: Events
    /// The example events, with your own photos in them and anything you've removed taken out.
    var events: [Event] {
        let shown = live + (examples ? data.night.map(Event.examples) ?? [] : [])
        return shown.map { e in
            var e = e; let gone = Set(data.gone ?? [])
            let mine = posts(at: e.id).compactMap { p in data.shots.first { $0.id == p.shot } }.map { s in
                Frame(id: s.id.uuidString, pic: pic(s), at: min(e.end, max(e.start, s.date)), by: data.name, shot: s.id)
            }
            e.frames = (e.frames.filter { !gone.contains($0.id) } + mine).sorted { $0.at < $1.at }; return e
        }
    }
    /// Other people's event photos. iOS may clear these when the phone is full, and they'll be fetched again.
    @ObservationIgnored private static let shelf: URL = {
        let u = URL.cachesDirectory.appending(path: "events");
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    func keep(_ d: Data, _ id: UUID) {
        guard let i = UIImage(data: d), i.size.width <= 6000, i.size.height <= 6000 else { return }
        try? d.write(to: Self.shelf.appending(path: id.uuidString + ".jpg"), options: .atomic)
    }
    func locate(_ id: UUID, _ lat: Double, _ lon: Double) {
        if let i = data.shots.firstIndex(where: { $0.id == id }) { data.shots[i].lat = lat; data.shots[i].lon = lon }
    }
    func event(_ id: String) -> Event? { events.first { $0.id == id } }
    /// Keeps the example night going: once it's over, tonight becomes the night.
    func setNight() {
        guard data.night.map({ Date().timeIntervalSince($0) > 4.4 * 3600 }) ?? true else { return }
        // A new example night starts empty. Your photos stay yours, they just aren't from this one.
        var d = data; let real = { (e: String?) in e.flatMap(UUID.init) != nil }
        d.posts = d.posts?.filter { real($0.event) }; d.gone = d.gone?.filter { real($0) }
        for i in d.shots.indices where !real(d.shots[i].event) { d.shots[i].event = nil }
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

    // MARK: Issues
    var issues: [Issue] { data.issues ?? [] }
    var mine: [Issue] { issues.filter { $0.ownerID.isEmpty }.sorted { $0.date > $1.date } }
    var theirs: [Issue] { issues.filter { !$0.ownerID.isEmpty }.sorted { $0.date > $1.date } }
    var stand: [Issue] { issues.sorted { $0.date > $1.date } + (examples ? [.example] : []) }
    func issue(_ id: UUID) -> Issue? { stand.first { $0.id == id } ?? (id == Issue.example.id ? .example : nil) }
    var nextNumber: Int { (mine.map(\.number).max() ?? 0) + 1 }
    var draft: Issue {
        get { data.draft ?? Issue() }
        set { data.draft = newValue }
    }

    /// Freshly printed photos land in the issue you're making.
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
    func publish() -> Issue {
        var i = draft; i.id = UUID(); i.number = nextNumber; i.date = Date(); i.owner = data.name;
        i.ads = myAds.map { Ad(id: $0.id, text: $0.text) }; i.pappedBy = pappedBy; i.caught = caught
        i.masthead = i.masthead.trimmed.isEmpty ? "Papped" : i.masthead.trimmed
        var d = data; d.issues = issues + [i]; d.draft = nil
        for f in friends { d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .issue, ref: i.id)]]) { $0 + $1 } }
        data = d; return i
    }
    func editAgain(_ i: Issue) {
        var c = i; c.id = UUID(); c.ads = []; c.isExample = false; c.owner = ""; draft = c; if !i.isExample { drop(i) }
    }
    func drop(_ i: Issue) {
        var d = data; d.issues = issues.filter { $0.id != i.id }; d.mail = d.mail?.mapValues { $0.filter { $0.ref != i.id } }; data = d
        let used = Set(issues.flatMap(\.pics).compactMap(\.file) + draft.pics.compactMap(\.file) + data.shots.map(\.id))
        i.pics.compactMap(\.file).filter { !used.contains($0) }.forEach(erase)
    }

    // MARK: Classifieds
    var myAds: [Ad] { data.myAds ?? [] }
    func place(_ t: String) { data.myAds = [Ad(text: t)] + myAds }
    func takeDown(_ a: Ad) { data.myAds = myAds.filter { $0.id != a.id } }
    /// Questions your friends are asking, newest issue first.
    var asked: [(ad: Ad, friend: Friend)] {
        var seen = Set<UUID>()
        return theirs.flatMap { i in friends.first { $0.id == i.ownerID }.map { f in i.ads.map { (ad: $0, friend: f) } } ?? [] }.filter {
            seen.insert($0.ad.id).inserted
        }
    }
    func answer(_ a: Ad, _ f: Friend, _ t: String) {
        var d = data; d.answered = (d.answered ?? [:]).merging([a.id.uuidString: t]) { $1 }
        d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .reply, ref: a.id, text: t)]]) { $0 + $1 }; data = d
    }

    // MARK: People
    var friends: [Friend] { data.friends ?? [] }
    var lookouts: [String] { data.lookouts ?? [] }
    /// Everyone you might point a camera at.
    var names: [String] { data.crew + friends.map(\.name).filter { !data.crew.contains($0) } }
    func isFriend(_ id: String) -> Bool { friends.contains { $0.id == id } }
    func befriend(_ id: String, _ name: String) {
        guard !isFriend(id), !isBlocked(id) else { return }
        var d = data; d.friends = friends + [Friend(id: id, name: name)]
        if let last = mine.first { d.mail = (d.mail ?? [:]).merging([id: [Letter(kind: .issue, ref: last.id)]]) { $0 + $1 } }
        data = d
    }
    func unfriend(_ f: Friend) {
        theirs.filter { $0.ownerID == f.id }.forEach(drop); var d = data; d.friends = friends.filter { $0.id != f.id }; d.mail?[f.id] = nil;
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
    func file(_ r: Report) { data.reports = (data.reports ?? []) + [r] }
    func look(_ n: String, _ on: Bool) { data.lookouts = lookouts.filter { $0 != n } + (on ? [n] : []) }
    func shots(of n: String) -> [Shot] { printed.filter { $0.who == n } }

    // MARK: Post, phone to phone
    func waitingFor(_ id: String) -> [Letter] { data.mail?[id] ?? [] }
    func queue(_ ids: Set<UUID>) {
        var box = data.mail ?? [:]
        for f in friends {
            let s = data.shots.filter { ids.contains($0.id) && $0.who == f.name && !$0.ofMe }.map { Letter(kind: .photo, ref: $0.id) };
            if !s.isEmpty { box[f.id, default: []] += s }
        }
        data.mail = box
    }
    func note(for l: Letter) -> Nearby.Note? {
        switch l.kind {
        case .photo:
            return (try? Data(contentsOf: dir.appending(path: l.ref.uuidString + ".jpg"))).map {
                .init(kind: .photo, letter: l.id.uuidString, jpeg: $0)
            }
        case .reply: return .init(kind: .reply, letter: l.id.uuidString, ad: l.ref, text: l.text)
        case .issue:
            guard let i = issue(l.ref) else { return nil }
            var ph: [String: Data] = [:]
            for f in Set(i.pics.compactMap(\.file)) {
                if let u = image(f)?.preparingThumbnail(of: CGSize(width: 840, height: 1069)), let d = u.jpegData(compressionQuality: 0.68)
                {
                    ph[f.uuidString] = d
                }
            }
            return .init(kind: .issue, letter: l.id.uuidString, issue: i, photos: ph)
        }
    }
    func delivered(_ letter: String) { data.mail = data.mail?.mapValues { $0.filter { $0.id.uuidString != letter } } }
    func receive(_ n: Nearby.Note, from id: String) {
        guard let f = friends.first(where: { $0.id == id }) else { return }
        func safe(_ d: Data) -> UIImage? { UIImage(data: d).flatMap { $0.size.width <= 4000 && $0.size.height <= 4000 ? $0 : nil } }
        switch n.kind {
        case .photo: if waiting.count < 60, let i = n.jpeg.flatMap(safe) { _ = add(i, who: data.name, by: f.name, ofMe: true) }
        case .reply:
            guard let a = n.ad, let t = n.text, let i = myAds.firstIndex(where: { $0.id == a }), myAds[i].replies.count < 50 else { return }
            data.myAds?[i].replies.append(Reply(from: f.name, text: String(t.prefix(500))))
        case .issue:
            guard var i = n.issue, i.stories.count <= 40, i.pics.count <= 200, !issues.contains(where: { $0.id == i.id }) else { return }
            var ids: [UUID: UUID] = [:]
            for (k, d) in n.photos ?? [:] {
                if let old = UUID(uuidString: k), safe(d) != nil {
                    let new = UUID();
                    if (try? d.write(to: dir.appending(path: new.uuidString + ".jpg"), options: .atomic)) != nil { ids[old] = new }
                }
            }
            func fix(_ p: Pic) -> Pic { var q = p; q.file = p.file.flatMap { ids[$0] }; return q }
            i.cover = i.cover.map(fix); for k in i.stories.indices { i.stories[k].pics = i.stories[k].pics.map(fix) }
            i.ownerID = f.id; i.owner = f.name; i.isExample = false; i.date = min(i.date, Date())
            data.issues = issues + [i]
            theirs.filter { $0.ownerID == f.id }.dropFirst(10).forEach(drop)
        default: break
        }
    }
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
