import CryptoKit
import UIKit

/// Somebody's name on a photo. Friends only see it once that person has said yes.
struct Named: Codable, Hashable, Identifiable { var id: String; var name: String; var ok = false }
/// Something said under a photo. It goes to whoever posted the photo, who passes it on to their friends.
struct Remark: Codable, Hashable, Identifiable {
    var id = UUID(); var pap: UUID; var byID: String; var by: String; var text: String; var date = Date(); var sig = Data()
    var signed: Data { Data("papped-remark-1|\(pap.uuidString)|\(id.uuidString)|\(byID)|".utf8) + Data(SHA256.hash(data: Data(text.utf8))) }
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
}

/// How a photo is saved: big enough to look perfect on any phone, small enough to send, and without where it was taken.
enum Negative {
    static let side: CGFloat = 2560, quality: CGFloat = 0.92, most = 8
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
        var files: [UUID] = [], taken = !images.isEmpty
        for (u, inApp) in images.prefix(Negative.most) {
            guard let (flat, d) = Negative.save(u) else { continue }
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
                [f.id: [Letter(kind: .pap, ref: p.id)] + (with.contains(f) ? [Letter(kind: .ask, ref: p.id)] : [])]) { $0 + $1 }
        }
        data = d; return p
    }
    /// The words or names changed. Friends get the new version without the photos again.
    private func reissue(_ id: UUID) {
        var d = data
        for f in friends {
            let old = d.mail?[f.id] ?? []
            if !old.contains(where: { $0.ref == id && ($0.kind == .pap || $0.kind == .edit) && d.posted?[$0.id.uuidString] == nil }) {
                d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .edit, ref: id)]]) { $0 + $1 }
            }
        }
        data = d
    }
    func edit(_ p: Pap, text: String) {
        guard let i = data.own?.firstIndex(where: { $0.id == p.id }), data.own?[i].text != text else { return }
        data.own?[i].text = String(text.trimmed.prefix(600)); reissue(p.id)
    }
    func unname(_ n: Named, on p: Pap) {
        guard let i = data.own?.firstIndex(where: { $0.id == p.id }) else { return }
        data.own?[i].tags?.removeAll { $0.id == n.id }; if n.ok { reissue(p.id) }
    }
    /// Takes one of your posts back, from here and from every friend's phone.
    func takeDown(_ id: UUID) {
        let p = data.own?.first { $0.id == id }; var d = data
        d.own?.removeAll { $0.id == id }; d.remarks?.removeAll { $0.pap == id }; d.circles?[id.uuidString] = nil;
        d.pleas?[id.uuidString] = nil
        for f in friends {
            d.mail = (d.mail ?? [:]).merging([f.id: [Letter(kind: .gone, ref: id)]]) { a, b in
                a.filter { $0.ref != id || $0.kind == .gone } + b
            }
        }
        data = d; p?.files.forEach(scrap)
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
        ((data.remarks ?? []) + (p.asset != nil ? Remark.examples(on: p) : [])).filter { $0.pap == p.id && !isBlocked($0.byID) }.sorted {
            $0.date < $1.date
        }
    }
    func remark(_ text: String, on p: Pap) {
        let t = String(text.trimmed.prefix(500)); guard !t.isEmpty else { return }
        var r = Remark(pap: p.id, byID: identity.id, by: data.name, text: t);
        r.sig = (try? identity.signing.signature(for: r.signed)) ?? Data()
        data.remarks = (data.remarks ?? []) + [r]; pass(r, on: p, except: nil)
    }
    /// Yours goes to all your friends. Someone else's photo goes to them, and they pass it on.
    fileprivate func pass(_ r: Remark, on p: Pap, except: String?) {
        let to = isMine(p) ? friends.map(\.id).filter { $0 != except } : p.owner.isEmpty ? [] : [p.owner]
        for f in to { post([Letter(kind: .remark, ref: r.id)], to: f) }
    }
    func unsay(_ r: Remark) {
        let p = pap(r.pap); data.remarks?.removeAll { $0.id == r.id }
        data.mail = data.mail?.mapValues { $0.filter { $0.ref != r.id } }; guard let p else { return }
        for f in isMine(p) ? friends.map(\.id) : p.owner.isEmpty ? [] : [p.owner] { post([Letter(kind: .gone, ref: r.id)], to: f) }
    }
    func chat(_ id: String) -> [Message] { data.chats?[id] ?? [] }
    func unread(_ id: String) -> Int { let r = data.read?[id] ?? .distantPast; return chat(id).filter { !$0.mine && $0.date > r }.count }
    var unreadChats: Int { friends.filter { unread($0.id) > 0 }.count }
    func saw(_ id: String) {
        if unread(id) > 0 { data.read = (data.read ?? [:]).merging([id: max(.now, chat(id).last?.date ?? .now)]) { $1 } }
    }
    func isWaiting(_ m: Message, for id: String) -> Bool { waitingFor(id).contains { $0.ref == m.id } }
    func forgetChat(_ id: String) {
        chatFiles(id).forEach(erase); let gone = Set(chat(id).map(\.id)); var d = data; d.chats?[id] = nil;
        d.mail?[id]?.removeAll { gone.contains($0.ref) }; data = d
    }

    func post(_ l: [Letter], to id: String) { data.mail = (data.mail ?? [:]).merging([id: l]) { $0 + $1 } }
    /// Your name, number or face changed, so friends get the new one.
    func announce(faces: Bool = false) {
        var d = data
        for f in friends where f.card != nil {
            let old = (d.mail?[f.id] ?? []).filter { $0.kind != .me || d.posted?[$0.id.uuidString] != nil }
            // A picture that hasn't left yet still has to go.
            let was = (d.mail?[f.id] ?? []).contains { $0.kind == .me && $0.text == "faces" }
            d.mail = (d.mail ?? [:]).merging([f.id: old + [Letter(kind: .me, ref: UUID(), text: faces || was ? "faces" : "")]]) { $1 }
        }
        data = d
    }
    func facts(faces: Bool) -> Facts {
        var f = Facts(name: data.name, username: data.username, papped: pappedBy, caught: caught, faced: data.faced, find: data.find);
        guard faces else { return f }
        f.faces = true; f.portrait = data.portrait.flatMap(raw)
        if let m = data.flip, let d = m.file.flatMap(raw) { f.sheet = d; f.flip = Flip(count: m.count, back: m.back, live: m.live) }
        return f
    }
    /// Your live photo, from the face check.
    func setPortrait(_ u: UIImage) {
        guard let (flat, d) = Negative.save(u, side: 900) else { return }
        let id = UUID(); guard write(d, id, flat) else { return }
        if let old = data.portrait { scrap(old) }; data.portrait = id; data.faced = .now; announce(faces: true)
    }

    // MARK: Files
    func raw(_ id: UUID) -> Data? { try? Data(contentsOf: dir.appending(path: id.uuidString + ".jpg")) }
    func write(_ d: Data, _ id: UUID, _ u: UIImage? = nil) -> Bool {
        guard (try? d.write(to: dir.appending(path: id.uuidString + ".jpg"), options: .atomic)) != nil else { return false }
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
        case .remark: return data.remarks?.first { $0.id == l.ref }.map { Note(kind: .remark, letter: l.id, remark: $0) }
        case .chat:
            return chat(to).first { $0.id == l.ref }.map { Note(kind: .chat, letter: l.id, jpeg: $0.file.flatMap(raw), message: $0) }
        case .touch: return Note(kind: .touch, letter: l.id, date: .now, ref: l.ref, text: l.text)
        case .me: return Note(kind: .me, letter: l.id, facts: facts(faces: l.text == "faces"))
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
            if data.claims?.contains(r) == true {
                let was = pappedBy; data.claims?.removeAll { $0 == r }; data.credits = (data.credits ?? [:]).merging([id: s]) { $1 }
                if pappedBy != was { announce() }
            } else {
                data.asks = (data.asks ?? []).filter { $0.pap != r } + [Ask(pap: r, from: id, sig: s)]
            }
        case .nudge:
            // Whoever sent it isn't the owner, so the photo has to be one you can already see.
            guard let r = n.ref, let p = data.paps?.first(where: { $0.id == r }), !isNamed(p),
                data.asks?.contains(where: { $0.pap == r }) != true
            else { return }
            data.asks = (data.asks ?? []) + [Ask(pap: r, from: p.owner)]
        case .answer:
            guard let r = n.ref, let i = data.own?.firstIndex(where: { $0.id == r }), let a = Answer(rawValue: n.text ?? "") else { return }
            let was = data.own?[i].tags?.first { $0.id == id }; var tags = (data.own?[i].tags ?? []).filter { $0.id != id }
            switch a {
            case .yes:
                tags.append(Named(id: id, name: f.name, ok: true)); data.own?[i].tags = tags; reissue(r)
                if was == nil { post([Letter(kind: .ask, ref: r)], to: id) }
            case .no, .down:
                data.own?[i].tags = tags; if was?.ok == true { reissue(r) }
                if a == .down { data.pleas = (data.pleas ?? [:]).merging([r.uuidString: [f.name]]) { Array(Set($0 + $1)) } }
            }
        case .remark:
            guard var r = n.remark, !r.text.isEmpty, r.text.count <= 500, data.remarks?.contains(where: { $0.id == r.id }) != true,
                let p = pap(r.pap),
                !isBlocked(r.byID), (data.remarks ?? []).filter({ $0.pap == r.pap }).count < 500
            else { return }
            r.by = String(r.by.prefix(40)); r.date = min(r.date, .now)
            if isMine(p) {
                guard r.byID == id, let c = f.card, Identity.signer(c)?.isValidSignature(r.sig, for: r.signed) == true else { return }
                r.by = f.name; data.remarks = (data.remarks ?? []) + [r]; pass(r, on: p, except: id)
            } else if p.owner == id, r.byID != identity.id {
                // The owner passes on what others said, but can't put words in the mouth of anyone you know.
                if let c = card(of: r.byID), Identity.signer(c)?.isValidSignature(r.sig, for: r.signed) != true { return }
                if r.byID == id { r.by = f.name }
                data.remarks = (data.remarks ?? []) + [r]
            }
        case .gone:
            guard let r = n.ref else { return }
            if let p = data.paps?.first(where: { $0.id == r && $0.owner == id }) { hidePap(p); return }
            guard let m = data.remarks?.first(where: { $0.id == r }), let p = pap(m.pap), m.byID == id || p.owner == id else { return }
            data.remarks?.removeAll { $0.id == r }
            if isMine(p) { for o in friends where o.id != id { post([Letter(kind: .gone, ref: r)], to: o.id) } }
        case .chat: hear(n, in: id, mine: false)
        case .touch: touched(n, in: id, mine: false)
        case .me:
            guard let x = n.facts, let i = data.friends?.firstIndex(where: { $0.id == id }) else { return }
            var g = f; let name = String(x.name.trimmed.prefix(40)); if !name.isEmpty { g.name = name }
            g.username = x.username.map { String($0.prefix(20)) }; g.papped = max(0, x.papped); g.caught = max(0, x.caught);
            g.faced = x.faced; g.find = x.find
            if let d = x.portrait, d.count < 1_500_000, let u = UIImage(data: d) {
                let new = UUID(); if write(d, new, u) { if let o = f.portrait { erase(o) }; g.portrait = new }
            }
            // Older versions sent the live photo every time and never said so.
            if x.faces == true {
                if let d = x.sheet, var m = x.flip, Flip.frames(d, count: m.count, small: true) != nil {
                    let new = UUID(); m.cut = m.back == .room ? nil : new; m.room = m.back == .room ? new : nil
                    if write(d, new) { [f.flip?.cut, f.flip?.room].compactMap { $0 }.forEach(erase); g.flip = m }
                } else if x.flip == nil {
                    [f.flip?.cut, f.flip?.room].compactMap { $0 }.forEach(erase); g.flip = nil
                }
            }
            data.friends?[i] = g
        case .wave: post([Letter(kind: .me, ref: UUID(), text: "faces")], to: id)
        default: break
        }
    }
    func tidy(_ t: [Named]?) -> [Named]? { t.map { $0.prefix(20).map { Named(id: $0.id, name: String($0.name.prefix(40)), ok: $0.ok) } } }
}
