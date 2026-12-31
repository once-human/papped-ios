import CryptoKit
import UIKit

/// Somebody's name on a photo. Friends only see it once that person has said yes.
struct Named: Codable, Hashable, Identifiable { var id: String; var name: String; var ok = false }
/// Something said under a photo. It goes to whoever posted the photo, who passes it on to their friends.
struct Remark: Codable, Hashable, Identifiable {
    var id = UUID(); var pap: UUID; var byID: String; var by: String; var text: String; var date = Date(); var sig = Data()
    /// The comment it's about, if it isn't about the photo. A single emoji about a comment is a reaction to it.
    var re: UUID?
    /// When the words were changed.
    var edited: Date?
    /// A sticker, or a moving picture, instead of the emoji.
    var art: Art?
    /// Where on the photo it was put, in thousandths. Nothing means the edge.
    var spot: Spot?
    struct Spot: Codable, Hashable {
        var x: Int, y: Int
        init(_ x: Double, _ y: Double) { self.x = Int(min(1, max(0, x)) * 1000); self.y = Int(min(1, max(0, y)) * 1000) }
        var ok: Bool { (0...1000).contains(x) && (0...1000).contains(y) }
    }
    var signed: Data {
        let words = Data(SHA256.hash(data: Data(text.utf8))), who = "\(pap.uuidString)|\(id.uuidString)|\(byID)|"
        guard re != nil || edited != nil || art != nil || spot != nil else { return Data(("papped-remark-1|" + who).utf8) + words }
        let more =
            "\(re?.uuidString ?? "")|\(edited.map { String($0.whole) } ?? "")|\(art.map { "\($0.hash).\($0.count)" } ?? "")|"
            + (spot.map { "\($0.x).\($0.y)|" } ?? "")
        return Data(("papped-remark-2|" + who + more).utf8) + words
    }
}
extension Date {
    /// Seconds, as a whole number. Somebody else's phone can send a date that isn't one.
    var whole: Int { let t = timeIntervalSince1970; return t.isFinite ? Int(min(1e11, max(-1e11, t))) : 0 }
    /// A date from somebody else: never in the future, never nonsense.
    var past: Date { timeIntervalSince1970.isFinite && timeIntervalSince1970 > 1e9 && self < .now ? self : .now }
}
extension Double {
    /// A number from somebody else, kept inside what it can sensibly be.
    func inside(_ r: ClosedRange<Double>) -> Double { isFinite ? min(r.upperBound, max(r.lowerBound, self)) : r.lowerBound }
}
/// The picture on a reaction. Each phone keeps its own copy, and the hash says it's the one that was signed.
struct Art: Codable, Hashable {
    var hash: String; var count: Int; var file: UUID?
    /// What it looks like when a phone can't show the picture.
    static let emoji = "💟"
    var flip: Flip? { file.map { Flip(cut: $0, count: count, back: .none, sticker: true) } }
    static func hash(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
}
/// "Right now": a few words, and a photo if you like, next to your name for a day.
struct Now: Codable, Hashable, Identifiable {
    var id = UUID(); var text: String; var date = Date(); var file: UUID?
    static let most = 80
    var isOn: Bool { date > .now.addingTimeInterval(-86400) }
}
/// One message in a chat. `mine` is worked out on each phone, never sent.
struct Message: Codable, Hashable, Identifiable {
    var id = UUID(); var text: String; var date = Date(); var mine = true
    /// The photo it's about, if there is one.
    var pap: UUID?
    /// A photo, or the sheet of a sticker, kept here under this name.
    var file: UUID?, flip: Flip?
    /// The message it answers, what each of you put on it, and whether the words were changed.
    var reply: UUID?, marks: [String: String]?, edited: Bool?
    /// The "right now" it answers. Kept as words, because those are gone in a day.
    var quote: String?
    /// When it got here, which can be long after it was written.
    var got: Date?
}
/// A photo kept locked on the server: where it is, and the key that opens it.
struct Blob: Codable, Hashable { var id: String; var key: Data }
/// Someone who put your name on a photo, and is waiting for your answer.
struct Ask: Codable, Hashable, Identifiable { var pap: UUID; var from: String; var sig: Data?; var id: UUID { pap } }
/// Someone you've asked to be friends, who hasn't answered yet.
struct Pending: Codable, Hashable, Identifiable {
    var id: String; var card: Data; var name: String; var username: String?; var date = Date()
}
/// What friends see at the top of your profile.
struct Facts: Codable, Hashable {
    var name: String; var username: String?; var papped: Int; var caught: Int; var portrait: Data?; var faced: Date?
    /// The moving picture, and how it's shown. Pictures are only sent when they change, and `faces` says this is one of those times.
    var faces: Bool?, sheet: Data?, flip: Flip?
    /// Whether friends' phones may suggest them in photos. Off unless they turn it on.
    var find: Bool?
    /// What they're up to, its photo, and the photo across the top of their profile.
    var now: Now?, nowPhoto: Data?, cover: Data?
}

/// How a photo is saved: big enough to look perfect on any phone, small enough to send, and without where it was taken.
enum Negative {
    static let side: CGFloat = 2560, quality: CGFloat = 0.92, most = 8
    typealias Packed = (UIImage, Data, Bool)
    static func pack(_ all: [(UIImage, Bool)]) -> [Packed] {
        all.prefix(most).compactMap { u, inApp in autoreleasepool { save(u).map { ($0.0, $0.1, inApp) } } }
    }
    static func save(_ u: UIImage, side: CGFloat = side) -> (UIImage, Data)? {
        let long = max(u.size.width * u.scale, u.size.height * u.scale), k = min(1, side / long)
        let size = CGSize(width: (u.size.width * u.scale * k).rounded(), height: (u.size.height * u.scale * k).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        // Drawing it again bakes in the rotation and leaves the location and camera details behind.
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true; f.preferredRange = .standard
        let flat = UIGraphicsImageRenderer(size: size, format: f).image { _ in u.draw(in: CGRect(origin: .zero, size: size)) }
        let d = NSMutableData()
        if let to = CGImageDestinationCreateWithData(d, "public.heic" as CFString, 1, nil), let cg = flat.cgImage {
            CGImageDestinationAddImage(to, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(to) { return (flat, d as Data) }
        }
        return flat.jpegData(compressionQuality: 0.92).map { (flat, $0) }
    }
}

extension Store {
    // MARK: Posting
    /// Everything you've posted yourself, newest first.
    var own: [Pap] { (data.own ?? []).sorted { $0.date > $1.date } }
    /// Posts photos you picked or took. Friends you name are asked first, and nobody sees their name until they say yes.
    @discardableResult func share(_ images: [(UIImage, Bool)], text: String, with: [Friend]) -> Pap? {
        share(packed: Negative.pack(images), text: text, with: with)
    }
    /// The same, with the slow part already done somewhere else.
    @discardableResult func share(packed images: [Negative.Packed], text: String, with: [Friend]) -> Pap? {
        var files: [UUID] = [], taken = !images.isEmpty
        for (flat, d, inApp) in images {
            let id = UUID(); guard write(d, id, flat) else { continue }
            files.append(id); taken = taken && inApp
        }
        guard let first = files.first else { return nil }
        var p = Pap(id: UUID(), who: data.name, by: "", date: .now, file: first)
        p.more = Array(files.dropFirst()); p.text = String(text.trimmed.prefix(600)); p.taken = taken
        p.tags = with.prefix(20).map { Named(id: $0.id, name: $0.name) }
        var d = data; d.own = (d.own ?? []) + [p]
        for f in friends {
            d.mail = (d.mail ?? [:]).merging(
                [f.id: [Letter(kind: .pap, ref: p.id)] + (with.contains { $0.id == f.id } ? [Letter(kind: .ask, ref: p.id)] : [])]) {
                    $0 + $1
                }
        }
        data = d; for f in with { ask(f.id, on: p.id) }; return p
    }
    /// Remembers who was asked, for good.
    private func ask(_ id: String, on p: UUID) {
        let old = data.asked?[p.uuidString] ?? []; guard !old.contains(id) else { return }
        data.asked = (data.asked ?? [:]).merging([p.uuidString: old + [id]]) { $1 }
    }
    /// Somebody in it wants it gone. It leaves every friend's phone, and only you keep it, with the photos you took.
    private func pull(_ p: Pap, for f: Friend) {
        let files = p.files; var d = data
        d.shots += files.map { Shot(id: $0, who: Self.nobody, by: data.name, date: p.date, stage: .printed) }; data = d
        takeDown(p.id, keeping: true); data.asked?[p.id.uuidString] = nil; tell(.pulled, f, p.text ?? "")
    }
    /// It's on its way or with somebody already, so changing it here isn't enough any more.
    func hasLeft(_ l: Letter) -> Bool {
        leaving.contains(l.id) || data.posted?[l.id.uuidString] != nil || data.taken?[l.id.uuidString]?.isEmpty == false
    }
    /// The words or names changed. Friends get the new version without the photos again.
    private func reissue(_ id: UUID) {
        var d = data
        for f in friends {
            let old = d.mail?[f.id] ?? []
            if !old.contains(where: { $0.ref == id && ($0.kind == .pap || $0.kind == .edit) && !hasLeft($0) }) {
                d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .edit, ref: id)]]) { $0 + $1 }
            }
        }
        data = d
    }
    func edit(_ p: Pap, text: String) {
        guard let i = data.own?.firstIndex(where: { $0.id == p.id }), data.own?[i].text != text else { return }
        data.own?[i].text = String(text.trimmed.prefix(600)); reissue(p.id)
    }
    /// Names somebody after posting. They're asked first, like always.
    func addName(_ f: Friend, on p: Pap) {
        guard let i = data.own?.firstIndex(where: { $0.id == p.id }), data.own?[i].tags?.contains(where: { $0.id == f.id }) != true,
            (data.own?[i].tags ?? []).count < 20
        else { return }
        // Read first, then change. Doing both at once stops the app.
        let tags = (data.own?[i].tags ?? []) + [Named(id: f.id, name: f.name)]; data.own?[i].tags = tags;
        post([Letter(kind: .ask, ref: p.id)], to: f.id); ask(f.id, on: p.id)
    }
    func unname(_ n: Named, on p: Pap) {
        guard let i = data.own?.firstIndex(where: { $0.id == p.id }) else { return }
        data.own?[i].tags?.removeAll { $0.id == n.id }; if n.ok { reissue(p.id) }
    }
    /// Takes one of your posts back, from here and from every friend's phone.
    func takeDown(_ id: UUID, keeping: Bool = false) {
        let p = data.own?.first { $0.id == id }; clear { $0.pap == id }; var d = data
        d.own?.removeAll { $0.id == id };
        d.pleas?[id.uuidString] = nil
        for f in friends {
            d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .gone, ref: id)]]) { a, b in
                a.filter { $0.ref != id || $0.kind == .gone } + b
            }
        }
        data = d; if !keeping { p?.files.forEach(scrap) }
    }
    /// Deletes a file and, later, its locked copy on the server.
    func scrap(_ file: UUID) {
        erase(file); guard let b = data.blobs?[file.uuidString] else { return }
        data.blobs?[file.uuidString] = nil; if data.lent?.contains(file.uuidString) == true { data.trash = (data.trash ?? []) + [b.id] }
        data.lent?.removeAll { $0 == file.uuidString }
    }
    /// The newest copy of a photo, wherever it's kept.
    func pap(_ id: UUID) -> Pap? { feed.first { $0.id == id } }
    /// Who said yes, plus the ones you're still waiting for on your own posts.
    func names(on p: Pap) -> [Named] { (p.tags ?? []).filter { $0.ok || isMine(p) } }

    // MARK: Names
    /// People asking to put your name on a photo.
    var asks: [Ask] { (data.asks ?? []).filter { a in isFriend(a.from) && data.paps?.contains { $0.id == a.pap } == true } }
    enum Answer: String { case yes, no, down }
    func answer(_ a: Ask, _ say: Answer) {
        let was = pappedBy; defer { if pappedBy != was { announce() } }
        var d = data; d.asks?.removeAll { $0.pap == a.pap }
        // Your name comes off here too, so you can still say "That's me" another day.
        if say != .yes, let i = d.paps?.firstIndex(where: { $0.id == a.pap }) { d.paps?[i].tags?.removeAll { $0.id == identity.id } }
        if say == .yes {
            if let s = a.sig { d.credits = (d.credits ?? [:]).merging([a.from: s]) { $1 } } else { d.claims = (d.claims ?? []) + [a.pap] }
        }
        d.mail = (d.mail ?? [:]).merging([a.from: [Letter(kind: .answer, ref: a.pap, text: say.rawValue)]]) { $0 + $1 }
        data = d
    }
    /// "That's me", on a photo where nobody has named you.
    func claim(_ p: Pap) { answer(Ask(pap: p.id, from: p.owner), .yes) }
    /// Tells a friend, and only them, that they're in somebody's photo.
    func nudge(_ f: Friend, _ p: Pap) { post([Letter(kind: .nudge, ref: p.id)], to: f.id) }
    func isNamed(_ p: Pap) -> Bool { p.tags?.contains { $0.id == identity.id } == true || data.claims?.contains(p.id) == true }
    /// Photos other people posted that you've put your name to.
    var withMe: [Pap] {
        (data.paps ?? []).filter { $0.tags?.contains { $0.id == identity.id && $0.ok } == true }.sorted { $0.date > $1.date }
    }

    // MARK: Talking
    func remarks(on p: Pap) -> [Remark] {
        let all = data.remarks ?? []
        if byPhoto == nil { byPhoto = Dictionary(grouping: all.filter { !isBlocked($0.byID) }, by: \.pap) }
        return ((byPhoto?[p.id] ?? []) + (p.asset != nil ? Remark.examples(on: p).filter { $0.pap == p.id } : [])).sorted {
            $0.date < $1.date
        }
    }
    func remark(_ text: String, on p: Pap, re: UUID? = nil, art: Data? = nil, count: Int = 1, spot: Remark.Spot? = nil) {
        let t = String(text.trimmed.prefix(500)); guard !t.isEmpty else { return }
        var r = Remark(pap: p.id, byID: identity.id, by: data.name, text: t); r.re = re; r.spot = spot
        if let art { let f = UUID(); guard write(art, f) else { return }; r.art = Art(hash: Art.hash(art), count: count, file: f) }
        r.sig = (try? identity.signing.signature(for: r.signed)) ?? Data()
        data.remarks = (data.remarks ?? []) + [r]; pass(r, on: p, except: nil)
    }
    /// Your own words, changed.
    func reword(_ r: Remark, _ text: String) {
        let t = String(text.trimmed.prefix(500))
        guard !t.isEmpty, t != r.text, !t.isEmoji, r.byID == identity.id, let p = pap(r.pap),
            let i = data.remarks?.firstIndex(where: { $0.id == r.id })
        else { return }
        var n = r; n.text = t; n.edited = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        n.sig = (try? identity.signing.signature(for: n.signed)) ?? Data(); data.remarks?[i] = n; pass(n, on: p, except: nil)
    }
    /// Takes comments away, with everything said about them and the pictures on them.
    func clear(_ gone: (Remark) -> Bool) {
        let out = (data.remarks ?? []).filter(gone), ids = Set(out.map(\.id)); guard !out.isEmpty else { return }
        let all = (data.remarks ?? []).filter { ids.contains($0.id) || $0.re.map(ids.contains) == true }, every = Set(all.map(\.id))
        all.compactMap(\.art?.file).forEach(erase); data.remarks?.removeAll { every.contains($0.id) }
        // A reaction to an answer goes with it, too.
        if data.remarks?.contains(where: { $0.re.map(every.contains) == true }) == true { clear { $0.re.map(every.contains) == true } }
    }
    /// Yours goes to all your friends. Someone else's photo goes to them, and they pass it on.
    fileprivate func pass(_ r: Remark, on p: Pap, except: String?) {
        let to = isMine(p) ? friends.map(\.id).filter { $0 != except } : p.owner.isEmpty ? [] : [p.owner]
        for f in to { post([Letter(kind: .remark, ref: r.id)], to: f) }
    }
    func unsay(_ r: Remark) {
        let p = pap(r.pap); clear { $0.id == r.id }
        data.mail = data.mail?.mapValues { $0.filter { $0.ref != r.id } }; guard let p else { return }
        for f in isMine(p) ? friends.map(\.id) : p.owner.isEmpty ? [] : [p.owner] { post([Letter(kind: .gone, ref: r.id)], to: f) }
    }
    func chat(_ id: String) -> [Message] { data.chats?[id] ?? [] }
    /// Counted from when they got here. A message can be written at two and arrive at three.
    func unread(_ id: String) -> Int {
        let r = data.read?[id] ?? .distantPast; return chat(id).filter { !$0.mine && ($0.got ?? $0.date) > r }.count
    }
    var unreadChats: Int { friends.filter { unread($0.id) > 0 }.count }
    func saw(_ id: String) {
        if unread(id) > 0 { data.read = (data.read ?? [:]).merging([id: .now]) { $1 } }
    }
    func isWaiting(_ m: Message, for id: String) -> Bool { waitingFor(id).contains { $0.ref == m.id } }
    func forgetChat(_ id: String) {
        // What hasn't reached them yet is taken back. The rest is theirs to keep.
        chatFiles(id).forEach(erase); let gone = Set(chat(id).map(\.id)); var d = data; d.chats?[id] = nil;
        d.mail?[id]?.removeAll { gone.contains($0.ref) && !hasLeft($0) }; data = d
    }

    func post(_ l: [Letter], to id: String) { data.mail = (data.mail ?? [:]).merging([id: l]) { $0 + $1 } }
    /// Your name, number, face or note changed, so friends get the new one.
    func announce(faces: Bool = false, now: Bool = false) {
        var d = data
        for f in friends where f.card != nil {
            let all = d.mail?[f.id] ?? [], old = all.filter { $0.kind != .me || hasLeft($0) }
            // A picture that hasn't left yet still has to go.
            let was = all.filter { $0.kind == .me }.map(\.text).joined()
            let say = (faces || was.contains("faces") ? "faces" : "") + (now || was.contains("now") ? "now" : "")
            d.mail = (d.mail ?? [:]).merging([f.id: old + [Letter(kind: .me, ref: UUID(), text: say)]]) { $1 }
        }
        data = d
    }
    func facts(faces: Bool, now: Bool = false) -> Facts {
        var f = Facts(name: data.name, username: data.username, papped: pappedBy, caught: caught, faced: data.faced, find: data.find)
        if let n = myNow { f.now = n; if faces || now { f.nowPhoto = n.file.flatMap(raw) } }
        guard faces else { return f }
        f.faces = true; f.cover = data.cover.flatMap(raw)
        if let m = data.flip, let d = m.file.flatMap(raw) {
            f.sheet = d; f.flip = Flip(count: m.count, back: m.back, live: m.live, chin: m.chin, hands: m.hands, sides: m.sides)
        }
        return f
    }

    // MARK: Right now
    var myNow: Now? { data.now.flatMap { $0.isOn ? $0 : nil } }
    func setNow(_ text: String, photo: UIImage? = nil) {
        let t = String(text.trimmed.prefix(Now.most)); var n = Now(text: t)
        if let photo, let (flat, d) = Negative.save(photo, side: 1400) { let f = UUID(); if write(d, f, flat) { n.file = f } }
        guard !t.isEmpty || n.file != nil else { return }
        data.now?.file.map(erase); data.now = n; announce(now: true)
    }
    func dropNow() { data.now?.file.map(erase); data.now = nil; announce() }
    /// Friends with something to say today. The ones you haven't read come first.
    var nows: [(friend: Friend, now: Now, new: Bool)] {
        friends.compactMap { f in f.now.flatMap { $0.isOn ? (f, $0, data.heard?.contains($0.id) != true) : nil } }.sorted {
            ($0.new ? 1 : 0, $0.now.date) > ($1.new ? 1 : 0, $1.now.date)
        }
    }
    func heard(_ n: Now) { if data.heard?.contains(n.id) != true { data.heard = Array(((data.heard ?? []) + [n.id]).suffix(400)) } }
    /// The photo across the top of your profile.
    func setCover(_ u: UIImage?) {
        var new: UUID?;
        if let u {
            guard let (flat, d) = Negative.save(u, side: 1600) else { return }; let id = UUID(); guard write(d, id, flat) else { return };
            new = id
        }
        data.cover.map(erase); data.cover = new; announce(faces: true)
    }
    /// The photo from the face check. It stays on this phone, where it's what new pictures of you are compared with. Nobody else gets it.
    func setPortrait(_ u: UIImage) {
        guard let (flat, d) = Negative.save(u, side: 900) else { return }
        let id = UUID(); guard write(d, id, flat) else { return }
        if let old = data.portrait { scrap(old) }; data.portrait = id; data.faced = .now; hidePortrait(); announce()
    }
    /// Keeps it out of iCloud and computer backups as well, and locked whenever the phone is.
    func hidePortrait() {
        guard let p = data.portrait else { return }; var u = dir.appending(path: p.uuidString + ".jpg"), v = URLResourceValues()
        v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: u.path)
    }

    // MARK: Files
    func raw(_ id: UUID) -> Data? { try? Data(contentsOf: dir.appending(path: id.uuidString + ".jpg")) }
    func write(_ d: Data, _ id: UUID, _ u: UIImage? = nil) -> Bool {
        guard (try? d.write(to: dir.appending(path: id.uuidString + ".jpg"), options: .atomic)) != nil else { full = true; return false }
        if let u { keep(u, id) }; return true
    }

    // MARK: What the new letters say
    func newNote(_ l: Letter, for to: String) -> Note? {
        switch l.kind {
        case .pap, .edit:
            guard var p = data.own?.first(where: { $0.id == l.ref }) else { return nil }
            // A name nobody has agreed to yet stays on this phone, except for the person it belongs to.
            p.tags = p.tags?.filter { $0.ok || $0.id == to }
            if l.kind == .edit { return Note(kind: .edit, letter: l.id, pap: p) }
            var ph: [String: Data] = [:]; for f in p.files { ph[f.uuidString] = raw(f) }
            return ph[p.file?.uuidString ?? ""] == nil ? nil : Note(kind: .pap, letter: l.id, pap: p, photos: ph)
        case .ask: return Note(kind: .ask, letter: l.id, ref: l.ref, sig: identity.vouch(for: to))
        case .answer, .gone, .nudge: return Note(kind: Note.Kind(rawValue: l.kind.rawValue)!, letter: l.id, ref: l.ref, text: l.text)
        case .remark:
            return data.remarks?.first { $0.id == l.ref }.map {
                Note(kind: .remark, letter: l.id, jpeg: $0.art?.file.flatMap(raw), remark: $0)
            }
        case .chat:
            return chat(to).first { $0.id == l.ref }.map { m in
                var m = m; m.got = nil; return Note(kind: .chat, letter: l.id, jpeg: m.file.flatMap(raw), message: m)
            }
        case .touch:
            return Note(
                kind: .touch, letter: l.id, jpeg: Message.art(String(l.text.dropFirst(5)))?.cut.flatMap(raw), date: .now, ref: l.ref,
                text: l.text)
        case .me: return Note(kind: .me, letter: l.id, facts: facts(faces: l.text.contains("faces"), now: l.text.contains("now")))
        case .wave: return Note(kind: .wave, letter: l.id)
        default: return nil
        }
    }
    func newArrival(_ n: Note, from f: Friend) {
        let id = f.id
        switch n.kind {
        case .edit:
            guard let p = n.pap, let i = data.paps?.firstIndex(where: { $0.id == p.id && $0.owner == id }) else { return }
            data.paps?[i].text = p.text.map { String($0.prefix(600)) }; data.paps?[i].tags = tidy(p.tags)
        case .ask:
            guard let r = n.ref, let s = n.sig, let c = f.card, Identity.vouched(s, for: identity.id, by: c),
                data.paps?.contains(where: { $0.id == r && $0.owner == id }) == true
            else { return }
            if data.noTags == true, data.claims?.contains(r) != true { answer(Ask(pap: r, from: id, sig: s), .no); return }
            if data.claims?.contains(r) == true {
                let was = pappedBy; data.claims?.removeAll { $0 == r }; data.credits = (data.credits ?? [:]).merging([id: s]) { $1 }
                if pappedBy != was { announce() }
            } else {
                data.asks = (data.asks ?? []).filter { $0.pap != r } + [Ask(pap: r, from: id, sig: s)]
            }
        case .nudge:
            // Whoever sent it isn't the owner, so the photo has to be one you can already see.
            guard let r = n.ref, let p = data.paps?.first(where: { $0.id == r }), !isNamed(p),
                data.asks?.contains(where: { $0.pap == r }) != true, data.noTags != true
            else { return }
            data.asks = (data.asks ?? []) + [Ask(pap: r, from: p.owner)]
        case .answer:
            guard let r = n.ref, let i = data.own?.firstIndex(where: { $0.id == r }), let a = Answer(rawValue: n.text ?? "") else { return }
            let was = data.own?[i].tags?.first { $0.id == id }; var tags = (data.own?[i].tags ?? []).filter { $0.id != id }
            // Anybody you put a name on can take it down themselves. A friend's guess can only ask you to.
            if a == .down, was != nil || data.asked?[r.uuidString]?.contains(id) == true, let p = data.own?[i] { pull(p, for: f); return }
            switch a {
            case .yes:
                tags.append(Named(id: id, name: f.name, ok: true)); data.own?[i].tags = tags; reissue(r); tell(.named, f, on: r)
                if was == nil { post([Letter(kind: .ask, ref: r)], to: id) }
            case .no, .down:
                data.own?[i].tags = tags; if was?.ok == true { reissue(r) }
                if a == .down { data.pleas = (data.pleas ?? [:]).merging([r.uuidString: [f.name]]) { Array(Set($0 + $1)) } }
            }
        case .remark:
            guard var r = n.remark, !r.text.isEmpty, r.text.count <= 500,
                (data.remarks?.first { $0.id == r.id }).map({
                    $0.byID == r.byID && ($0.edited ?? .distantPast) < (r.edited ?? .distantPast)
                }) != false,
                let p = pap(r.pap), !isWithdrawn(r.id, by: [r.byID, id]), !r.byID.isEmpty,
                !isBlocked(r.byID), (data.remarks ?? []).filter({ $0.pap == r.pap }).count < 500
            else { return }
            if r.spot?.ok == false { return }
            r.by = String(r.by.prefix(40)); r.date = r.date.past; let sent = r.art; r.art?.file = nil
            /// Puts it in, or puts the new words in its place.
            func put(_ r: Remark) {
                var r = r
                if let i = data.remarks?.firstIndex(where: { $0.id == r.id }) { r.art = data.remarks?[i].art; data.remarks?[i] = r; return }
                if let a = sent {
                    let f = UUID(); r.art?.file = nil
                    if let d = n.jpeg, Art.hash(d) == a.hash, Flip.frames(d, count: a.count, small: true) != nil, write(d, f) {
                        r.art?.file = f
                    }
                }
                data.remarks = (data.remarks ?? []) + [r]
            }
            if isMine(p) {
                guard r.byID == id, let c = f.card, Identity.signer(c)?.isValidSignature(r.sig, for: r.signed) == true else { return }
                let new = data.remarks?.contains { $0.id == r.id } != true
                r.by = f.name; put(r); pass(r, on: p, except: id); if new { heard(of: r, from: f) }
            } else if p.owner == id, r.byID != identity.id {
                // The owner passes on what others said, but can't put words in the mouth of anyone you know.
                if let c = card(of: r.byID), Identity.signer(c)?.isValidSignature(r.sig, for: r.signed) != true { return }
                // Somebody you don't know can have the same name as somebody you do.
                if r.byID == id {
                    r.by = f.name
                } else if card(of: r.byID) == nil, friends.contains(where: { $0.name == r.by }) {
                    r.by = "\(r.by), \(f.name)’s friend"
                }
                let new = data.remarks?.contains { $0.id == r.id } != true; put(r)
                if new, let w = friends.first(where: { $0.id == r.byID }) { heard(of: r, from: w) }
            }
        case .gone:
            guard let r = n.ref else { return }
            // It may still be on its way, from the server or in somebody's pocket.
            data.withdrawn = Array(((data.withdrawn ?? []) + ["\(id)|\(r.uuidString)"]).suffix(1000))
            if let p = data.paps?.first(where: { $0.id == r && $0.owner == id }) { hidePap(p); return }
            if let i = theirs.first(where: { $0.id == r && $0.ownerID == id }) { drop(i); return }
            guard let m = data.remarks?.first(where: { $0.id == r }), let p = pap(m.pap), m.byID == id || p.owner == id else { return }
            clear { $0.id == r }
            if isMine(p) { for o in friends where o.id != id { post([Letter(kind: .gone, ref: r)], to: o.id) } }
        case .chat: hear(n, in: id, mine: false)
        case .touch: touched(n, in: id, mine: false)
        case .me:
            guard let x = n.facts, let i = data.friends?.firstIndex(where: { $0.id == id }) else { return }
            var g = f; let name = String(x.name.trimmed.prefix(40)); if !name.isEmpty { g.name = name }
            g.username = x.username.map { String($0.prefix(20)) }; g.papped = max(0, x.papped); g.caught = max(0, x.caught);
            g.faced = x.faced; g.find = x.find
            // Older versions sent the photo from the face check. It's private now, so any that came are thrown away.
            if let o = f.portrait { erase(o); g.portrait = nil }
            // Older versions sent the live photo every time and never said so.
            if x.faces == true {
                if let d = x.sheet, var m = x.flip?.sane, Flip.frames(d, count: m.count, small: true) != nil {
                    let new = UUID(); m.cut = m.back == .room ? nil : new; m.room = m.back == .room ? new : nil
                    if write(d, new) { [f.flip?.cut, f.flip?.room].compactMap { $0 }.forEach(erase); g.flip = m }
                } else if x.flip == nil {
                    [f.flip?.cut, f.flip?.room].compactMap { $0 }.forEach(erase); g.flip = nil
                }
                f.cover.map(erase); g.cover = nil
                if let d = x.cover, d.count < 6_000_000, let u = UIImage(data: d) {
                    let new = UUID(); if write(d, new, u) { g.cover = new }
                }
            }
            if let w = x.now, w.isOn {
                if w.id != f.now?.id {
                    f.now?.file.map(erase); g.now = Now(id: w.id, text: String(w.text.prefix(Now.most)), date: w.date.past)
                }
                if g.now?.file == nil, let d = x.nowPhoto, d.count < 5_000_000, let u = UIImage(data: d) {
                    let new = UUID(); if write(d, new, u) { g.now?.file = new }
                }
            } else {
                f.now?.file.map(erase); g.now = nil
            }
            data.friends?[i] = g
        case .wave: post([Letter(kind: .me, ref: UUID(), text: "faces")], to: id)
        default: break
        }
    }
    /// Somebody said something on yours, or under your own words.
    func heard(of r: Remark, from f: Friend) {
        if let k = r.re, data.remarks?.first(where: { $0.id == k })?.byID == identity.id {
            tell(r.text.isEmoji ? .stuck : .answered, f, on: r.pap, r.text)
        } else if let p = pap(r.pap), isMine(p) {
            tell(r.text.isEmoji ? .stuck : .said, f, on: r.pap, r.text)
        }
    }
    func isWithdrawn(_ r: UUID, by: [String]) -> Bool {
        data.withdrawn?.contains { w in by.contains { w == "\($0)|\(r.uuidString)" } } == true
    }
    func tidy(_ t: [Named]?) -> [Named]? { t.map { $0.prefix(20).map { Named(id: $0.id, name: String($0.name.prefix(40)), ok: $0.ok) } } }
}
