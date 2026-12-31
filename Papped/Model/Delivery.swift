import UIKit

/// Everything that goes between phones: what's waiting for whom, what arrives, and what you're looking after for somebody else.
///
/// Nothing here knows how things travel. Nearby and Online empty the same queue, and since parcels are sealed for
/// one person, neither a carrier nor the server can open what it passes on.
extension Store: Desk {
    static let mostHeld = 80, biggestParcel = 12_000_000, holdFor = 21.0 * 86400
    var safe: URL { dir.appending(path: "carried") }
    private func box(_ l: UUID) -> URL { safe.appending(path: l.uuidString) }

    var myName: String { data.name }
    var showsName: Bool { data.hidden == false || adding }
    var friendIDs: [String] { friends.filter { $0.card != nil }.map(\.id) }
    func card(of id: String) -> Data? { friends.first { $0.id == id }?.card }

    // MARK: Letters
    func waitingFor(_ id: String) -> [Letter] { data.mail?[id] ?? [] }
    func letters(for id: String) -> [UUID] { waitingFor(id).map(\.id) }
    func delivered(_ letter: UUID) {
        leaving.remove(letter); data.mail = data.mail?.mapValues { $0.filter { $0.id != letter } }; data.taken?[letter.uuidString] = nil;
        data.posted?[letter.uuidString] = nil
    }
    /// Photos you took of friends, on their way to them.
    func queue(_ ids: Set<UUID>) {
        var post = data.mail ?? [:]
        for f in friends {
            let sent = Set((post[f.id] ?? []).filter { $0.kind == .photo }.map(\.ref))
            // Named before they were here means it could be somebody else with that name, so you're asked first.
            let s = data.shots.filter {
                ids.contains($0.id) && !$0.ofMe && isOf($0, f) && !sent.contains($0.id) && ($0.whoID != nil || $0.date >= f.since)
            }.map {
                Letter(kind: .photo, ref: $0.id)
            }
            if !s.isEmpty { post[f.id, default: []] += s }
        }
        data.mail = post
    }
    func note(_ letter: UUID, for id: String) -> Note? { waitingFor(id).first { $0.id == letter }.flatMap { note($0, for: id) } }
    func isPending(_ id: String) -> Bool { data.pending?.contains { $0.id == id } == true }
    private func note(_ l: Letter, for id: String) -> Note? {
        func jpeg() -> Data? { try? Data(contentsOf: dir.appending(path: l.ref.uuidString + ".jpg")) }
        let shot = data.shots.first { $0.id == l.ref }
        switch l.kind {
        case .photo: return jpeg().map { Note(kind: .photo, letter: l.id, jpeg: $0, date: shot?.date, sig: identity.vouch(for: id)) }
        case .pap where data.own?.contains { $0.id == l.ref } != true:
            guard let shot, let d = jpeg() else { return nil }
            return Note(
                kind: .pap, letter: l.id, jpeg: d,
                pap: Pap(id: shot.id, who: data.name, by: shot.by, byID: shot.from, date: shot.date, file: shot.id, taken: true))
        case .circle: return nil
        case .issue:
            guard let i = issue(l.ref) else { return nil }
            var ph: [String: Data] = [:]
            for f in Set(i.pics.compactMap(\.file)) {
                if let u = image(f)?.preparingThumbnail(of: CGSize(width: 840, height: 1069)), let d = u.jpegData(compressionQuality: 0.68)
                {
                    ph[f.uuidString] = d
                }
            }
            return Note(kind: .issue, letter: l.id, issue: i, photos: ph)
        case .reply: return nil
        default: return newNote(l, for: id)
        }
    }
    /// False means there's no room right now, so whoever is handing it over should hold on to it.
    @discardableResult func receive(_ n: Note, from id: String, by carrier: String?) -> Bool {
        guard isFriend(id), data.seen?.contains(n.letter) != true else { return true }
        if n.kind == .photo, waiting.count >= 500 { return false }
        full = false; take(n, from: id, by: carrier)
        // Nothing is ever called delivered unless it's really here, and saved.
        guard !full else { return false }
        data.seen = Array(((data.seen ?? []) + [n.letter]).suffix(2000)); return flush()
    }
    func take(_ n: Note, from id: String, by carrier: String?) {
        guard let f = friends.first(where: { $0.id == id }) else { return }
        func good(_ d: Data) -> UIImage? { UIImage(data: d).flatMap { $0.size.width <= 4000 && $0.size.height <= 4000 ? $0 : nil } }
        func keep(_ d: Data) -> UUID? {
            let new = UUID(); guard good(d) != nil else { return nil }; return write(d, new) ? new : nil
        }
        switch n.kind {
        case .photo:
            guard let i = n.jpeg.flatMap(good),
                let s = add(i, who: data.name, by: f.name, ofMe: true, date: (n.date ?? .now).past)
            else { return }
            if let k = data.shots.firstIndex(where: { $0.id == s.id }) {
                data.shots[k].from = id;
                if let g = n.sig, let c = f.card, Identity.vouched(g, for: identity.id, by: c) { data.shots[k].sig = g }
            }
            if let c = carrier.flatMap({ c in friends.first { $0.id == c }?.name }), let k = data.shots.firstIndex(where: { $0.id == s.id })
            {
                data.shots[k].via = c
            }
        case .pap:
            // The name is always the friend's own, whatever the message says.
            guard var p = n.pap, pap(p.id) == nil, !isWithdrawn(p.id, by: [id]) else { return }
            let from = p.files; var into: [UUID] = [], blobs = data.blobs ?? [:]
            for f in from.prefix(Negative.most) {
                guard let new = (n.photos?[f.uuidString] ?? (f == from.first ? n.jpeg : nil)).flatMap(keep) else { continue }
                into.append(new); if let b = p.blobs?[f.uuidString] { blobs[new.uuidString] = b }
            }
            if from.isEmpty, let new = n.jpeg.flatMap(keep) { into = [new] }
            guard let file = into.first, !full else { into.forEach(erase); return }
            data.blobs = blobs; p.blobs = nil; p.more = into.count > 1 ? Array(into.dropFirst()) : nil
            p.who = f.name; p.owner = f.id; p.by = String(p.by.prefix(40)); p.asset = nil; p.file = file; p.date = p.date.past;
            p.x = p.x?.inside(0...1); p.y = p.y?.inside(0...1)
            p.text = p.text.map { String($0.prefix(600)) }; p.tags = tidy(p.tags)
            let all = ((data.paps ?? []) + [p]).sorted { $0.date > $1.date }
            data.paps = Array(all.prefix(300)); all.dropFirst(300).flatMap(\.files).forEach(scrap)
            if p.byID == identity.id { tell(.kept, f, on: p.id) }
        case .issue:
            guard var i = n.issue, i.stories.count <= 40, i.pics.count <= 200, !issues.contains(where: { $0.id == i.id }),
                !isWithdrawn(i.id, by: [id])
            else { return }
            var ids: [UUID: UUID] = [:]
            for (k, d) in n.photos ?? [:] { if let old = UUID(uuidString: k), let new = keep(d) { ids[old] = new } }
            func fix(_ p: Pic) -> Pic {
                var q = p; q.file = p.file.flatMap { ids[$0] }; q.x = p.x.inside(0...1); q.y = p.y.inside(0...1);
                q.zoom = p.zoom.inside(1...8); return q
            }
            i.cover = i.cover.map(fix); for k in i.stories.indices { i.stories[k].pics = i.stories[k].pics.map(fix) }
            i.ownerID = f.id; i.owner = f.name; i.isExample = false; i.replaces = nil; i.date = i.date.past
            data.issues = issues + [i]
            theirs.filter { $0.ownerID == f.id }.dropFirst(20).forEach(drop)
        default: newArrival(n, from: f)
        }
    }

    // MARK: Yours, carried by a friend
    private func untaken(_ id: String, _ carrier: String) -> [Letter] {
        waitingFor(id).filter { data.taken?[$0.id.uuidString]?.contains(carrier) != true }
    }
    func wanting(besides carrier: String) -> [String] { friendIDs.filter { $0 != carrier && !untaken($0, carrier).isEmpty } }
    func parcel(to id: String, by carrier: String) -> Parcel? {
        guard let c = card(of: id) else { return nil }
        for l in untaken(id, carrier) {
            if let n = note(l, for: id), let d = try? Wire.encode(n), d.count <= Self.biggestParcel,
                let p = identity.wrap(d, letter: l.id, to: c)
            {
                return p
            }
        }
        return nil
    }
    func took(_ letter: UUID, carrier: String) {
        let old = data.taken?[letter.uuidString] ?? []
        data.taken = (data.taken ?? [:]).merging([letter.uuidString: old + [carrier]]) { $1 }
    }
    /// The friends looking after something of yours for this person.
    func carriers(for id: String) -> [String] {
        let ids = Set(waitingFor(id).flatMap { data.taken?[$0.id.uuidString] ?? [] });
        return friends.filter { ids.contains($0.id) }.map(\.name)
    }
    /// It got there. Only believed if the person it was for signed for it.
    func confirmed(_ r: [Receipt]) {
        for x in r {
            for f in friends where waitingFor(f.id).contains(where: { $0.id == x.letter }) {
                if let c = f.card, Identity.isReceipt(x.sig, for: x.letter, by: c) { delivered(x.letter) }
            }
        }
    }

    // MARK: Theirs, carried by you
    var carries: Bool { data.carries ?? true }
    func carry(_ p: Parcel, from id: String) -> Bool {
        dropOld()
        guard carries, p.box.count <= Self.biggestParcel + 4096, (data.held ?? []).count < Self.mostHeld else { return false }
        if data.held?.contains(where: { $0.letter == p.letter }) == true { return true }
        try? FileManager.default.createDirectory(at: safe, withIntermediateDirectories: true)
        guard let d = try? Wire.encode(p), (try? d.write(to: box(p.letter), options: .atomic)) != nil else { return false }
        data.held = (data.held ?? []) + [Held(letter: p.letter, to: p.to, from: id)]; return true
    }
    func carried(for id: String) -> [Parcel] {
        guard let h = data.held?.first(where: { $0.to == id }) else { return [] }
        if let p = (try? Data(contentsOf: box(h.letter))).flatMap({ try? Wire.decode(Parcel.self, $0) }) { return [p] }
        letGo(h.letter); return carried(for: id)
    }
    func handedOver(_ letter: UUID, receipt: Data?) {
        if let sig = receipt, let h = data.held?.first(where: { $0.letter == letter }) {
            data.receipts = (data.receipts ?? [:]).merging([h.from: [Receipt(letter: letter, sig: sig)]]) { Array(($0 + $1).suffix(500)) }
        }
        letGo(letter)
    }
    func receipts(for id: String) -> [Receipt] { data.receipts?[id] ?? [] }
    func passedOn(_ r: [Receipt]) { data.receipts = data.receipts?.mapValues { $0.filter { !r.contains($0) } } }
    func letGo(_ letter: UUID) { data.held?.removeAll { $0.letter == letter }; try? FileManager.default.removeItem(at: box(letter)) }
    func dropOld() { (data.held ?? []).filter { -$0.date.timeIntervalSinceNow > Self.holdFor }.forEach { letGo($0.letter) } }
    /// What you're carrying, by who it's for.
    var carrying: [(friend: Friend, count: Int)] {
        friends.compactMap { f in
            let n = (data.held ?? []).filter { $0.to == f.id }.count; return n == 0 ? nil : (f, n)
        }
    }
}
