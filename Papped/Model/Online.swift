import CryptoKit
import UIKit

/// The part of Papped that works when your friends aren't next to you.
///
/// Letters are sealed on this phone before they leave it, and each photo is locked once and stored once, however many friends see it.
/// The server passes things on. It can't open them, and it isn't told which friend a letter came from.
@MainActor @Observable final class Online {
    struct Me: Decodable, Equatable {
        var phone: Bool; var username: String?; var papped: Int?; var inside: Bool?; var ahead: Int?; var portrait: Bool?; var lost: Bool?
    }
    /// What anyone can see about somebody: a name, one live photo, and how many people have papped them.
    struct Person: Decodable, Identifiable, Hashable {
        var id: String, card: Data, username: String?, name: String, portrait: Bool, papped: Int
        var friend: Friend { Friend(id: id, name: name, card: card, username: username) }
    }
    struct Text: Decodable, Equatable { var number: String; var text: String }
    private struct Waiting: Decodable { var letter: UUID; var size: Int }
    private struct Free: Decodable { var free: Bool }
    private struct Signed: Decodable { var letter: UUID; var sig: Data }

    @ObservationIgnored let server: Server?
    @ObservationIgnored private weak var store: Store?
    private(set) var me: Me?
    /// People asking to be your friend.
    private(set) var asks: [Person] = []
    private(set) var offline = false
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var pushing: Task<Void, Never>?
    @ObservationIgnored private var again = false
    /// What the server was last told, so it's only told again when something changes.
    @ObservationIgnored private var doors = ""
    @ObservationIgnored private var shut: [String: Date] = [:]
    @ObservationIgnored private var stuck: Set<UUID> = []
    @ObservationIgnored private var saved = Data()
    @ObservationIgnored private var savedAt = Date.distantPast
    @ObservationIgnored private var faces: [String: UIImage] = [:]

    init(_ server: Server? = Server()) { self.server = server }
    var exists: Bool { server != nil }
    var isOn: Bool { me?.phone == true && me?.inside == true }
    private func need() throws -> (Server, Store, Identity) {
        guard let server, let store else { throw Trouble.refused(0, "Papped isn't online yet.") }; return (server, store, store.identity)
    }
    func attach(_ s: Store) { store = s }

    // MARK: Signing up
    /// The text to send us. Whoever's number it comes from is who you are, so nobody can type in somebody else's.
    func askForText() async throws -> Text {
        let (s, st, me) = try need(); if !st.data.joined, !Camera.isTest { me.save() }
        return try await s.json(Text.self, "POST", "/v1/start", [:], as: me)
    }
    @discardableResult func refresh() async throws -> Me {
        let (s, st, i) = try need(), m = try await s.json(Me.self, "GET", "/v1/me", as: i)
        if me != m { me = m }
        if st.data.phoned != m.phone { st.data.phoned = m.phone };
        if m.phone, st.data.username != m.username { st.data.username = m.username }
        return m
    }
    func waitForText() async throws -> Bool {
        for _ in 0..<90 {
            if (try? await refresh())?.phone == true { return true }
            try await Task.sleep(for: .seconds(2))
        }
        return false
    }
    func isFree(_ u: String) async throws -> Bool {
        let (s, _, i) = try need(); return try await s.json(Free.self, "GET", "/v1/free/\(Self.path(u))", as: i).free
    }
    func save(name: String? = nil, username: String? = nil, place: String? = nil) async throws {
        let (s, st, i) = try need(); var b: [String: Any] = [:]
        if let name { b["name"] = name }; if let username { b["username"] = username }; if let place { b["place"] = place }
        me = try await s.json(Me.self, "PUT", "/v1/me", b, as: i); if let u = me?.username { st.data.username = u }
    }
    /// The picture people see before you're friends, if you've said they may. Nothing takes the old one away.
    func sendPicture(_ u: UIImage?) async throws {
        let (s, _, i) = try need()
        guard let j = u?.jpegData(compressionQuality: 0.82) else { try await s.call("DELETE", "/v1/me/portrait", as: i); return }
        try await s.call("PUT", "/v1/me/portrait", j, as: i)
    }
    static func path(_ u: String) -> String {
        u.trimmed.lowercased().replacingOccurrences(of: "@", with: "").addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "._"))) ?? "-"
    }

    // MARK: Finding people
    func find(_ username: String) async throws -> Person {
        let (s, _, i) = try need(), p = try await s.json(Person.self, "GET", "/v1/people/\(Self.path(username))", as: i)
        // The server can't hand over somebody else's keys under this id.
        guard Identity.id(of: p.card) == p.id else { throw Trouble.refused(500, "Something's wrong with that account.") }; return p
    }
    func face(_ p: Person) async -> UIImage? {
        if let f = faces[p.id] { return f }; guard p.portrait, let (s, _, i) = try? need() else { return nil }
        let u = (try? await s.call("GET", "/v1/face/\(p.id)", as: i)).flatMap(UIImage.init(data:)); faces[p.id] = u; return u
    }
    func ask(_ p: Person) async throws {
        let (s, st, i) = try need(); guard !st.isFriend(p.id), !st.isBlocked(p.id), p.id != i.id else { return }
        if asks.contains(where: { $0.id == p.id }) { try await accept(p); return }
        // They need a door to come back through, so it's opened before they're asked.
        if !st.isPending(p.id) {
            st.data.pending = (st.data.pending ?? []) + [Pending(id: p.id, card: p.card, name: p.name, username: p.username)]
        }
        try await openDoors(); try await s.call("PUT", "/v1/asks/\(p.id)", as: i)
    }
    func accept(_ p: Person) async throws {
        let (s, st, i) = try need(); st.befriend(p.card, p.name)
        if let k = st.data.friends?.firstIndex(where: { $0.id == p.id }) { st.data.friends?[k].username = p.username }
        asks.removeAll { $0.id == p.id }; shut[p.id] = nil
        try await openDoors(); try await s.call("DELETE", "/v1/asks/\(p.id)", as: i); kick()
    }
    func decline(_ p: Person) async {
        asks.removeAll { $0.id == p.id }; if let (s, _, i) = try? need() { _ = try? await s.call("DELETE", "/v1/asks/\(p.id)", as: i) }
    }

    // MARK: Staying connected
    func start() {
        guard server != nil, loop == nil else { return }
        loop = Task { [weak self] in
            var wait = 2.0
            while !Task.isCancelled {
                do { try await self?.round(); wait = 2 } catch is CancellationError { return } catch {
                    if case .offline? = error as? Trouble { self?.offline = true }
                    try? await Task.sleep(for: .seconds(wait)); wait = min(60, wait * 2)
                }
            }
        }
    }
    func stop() { loop?.cancel(); loop = nil }
    /// One turn: say who we are, send what's waiting, then hold the line until something arrives.
    func round(hold: Int = 25) async throws {
        let (s, st, i) = try need()
        try await refresh(); if offline { offline = false }
        guard isOn else { try await Task.sleep(for: .seconds(hold == 0 ? 0 : 8)); return }
        try await openDoors()
        let a = try await s.json([Person].self, "GET", "/v1/asks", as: i).filter {
            !st.isFriend($0.id) && !st.isBlocked($0.id) && Identity.id(of: $0.card) == $0.id
        }
        if a != asks { asks = a }
        kick(); try await collect(try await s.json([Waiting].self, "GET", "/v1/box?wait=0", as: i)); await pushing?.value
        try await receipts(); try await fetchMissing(); try await backUp()
        if hold > 0 {
            try await collect(try await s.json([Waiting].self, "GET", "/v1/box?wait=\(hold)", as: i, timeout: Double(hold) + 20))
        }
    }
    /// Something new to send. Runs beside the line that's waiting, so nothing you do has to wait for it.
    func kick() {
        guard isOn else { return }
        if pushing != nil { again = true; return }
        pushing = Task { [weak self] in
            repeat { self?.again = false; await self?.push() } while self?.again == true && !Task.isCancelled
            self?.pushing = nil
        }
    }
    private func openDoors() async throws {
        let (s, st, i) = try need()
        let cards = [i.card] + st.friends.compactMap(\.card) + (st.data.pending ?? []).map(\.card)
        let d = cards.compactMap { i.door(to: $0, box: i.id) }.map { Data(SHA256.hash(data: $0)).base64EncodedString() }.sorted()
        let k = d.joined(); guard k != doors else { return }
        try await s.call("PUT", "/v1/box", try JSONSerialization.data(withJSONObject: ["doors": d]), as: i); doors = k
    }

    // MARK: Sending
    private func push() async {
        guard let (s, st, i) = try? need() else { return }
        for f in st.friends {
            guard let card = f.card, (shut[f.id] ?? .distantPast) < .now, let door = i.door(to: card, box: f.id) else { continue }
            for l in st.waitingFor(f.id) where !stuck.contains(l.id) {
                if let d = st.data.posted?[l.id.uuidString], -d.timeIntervalSinceNow < 30 * 86400 { continue }
                guard var n = st.note(l.id, for: f.id) else { st.delivered(l.id); continue }
                do {
                    if n.kind == .pap, var p = n.pap {
                        var b: [String: Blob] = [:]
                        for x in p.files { b[x.uuidString] = try await lend(x) }
                        p.blobs = b; n.pap = p; n.photos = nil; n.jpeg = nil
                    }
                    guard let d = try? Wire.encode(n), d.count <= Store.biggestParcel, let p = i.wrap(d, letter: l.id, to: card),
                        let body = try? Wire.encode(p)
                    else { stuck.insert(l.id); continue }
                    try await s.call(
                        "POST", "/v1/box/\(f.id)/\(l.id.uuidString)", body, headers: ["x-door": door.base64EncodedString()], timeout: 180)
                    st.data.posted = (st.data.posted ?? [:]).merging([l.id.uuidString: .now]) { $1 }
                    if n.kind == .chat || n.kind == .touch { await copyToMyself(n, f.id) }
                } catch Trouble.refused(let c, _) {
                    if c == 413 { stuck.insert(l.id); continue }
                    // They haven't added you back, aren't online yet, or their box is full. It still goes phone to phone.
                    shut[f.id] = .now.addingTimeInterval(60); break
                } catch { return }
            }
        }
        for (id, sig) in st.data.credits ?? [:] where st.data.counted?.contains(id) != true {
            let b = try? JSONSerialization.data(withJSONObject: ["by": id, "sig": sig.base64EncodedString()])
            do { try await s.call("POST", "/v1/papped", b, as: i) } catch Trouble.refused(let c, _) where c == 401 || c == 404 {} catch {
                continue
            }
            st.data.counted = (st.data.counted ?? []) + [id]
        }
        for b in st.data.trash ?? [] {
            if (try? await s.call("DELETE", "/v1/blob/\(b)", as: i)) != nil { st.data.trash?.removeAll { $0 == b } }
        }
        await sendReports()
    }
    /// So a new phone can show both sides of a chat. Sealed to your own key.
    private func copyToMyself(_ n: Note, _ to: String) async {
        guard let (s, _, i) = try? need(), let door = i.door(to: i.card, box: i.id) else { return }
        var n = n; n.to = to; n.letter = UUID()
        guard let d = try? Wire.encode(n), let p = i.wrap(d, letter: n.letter, to: i.card), let body = try? Wire.encode(p) else { return }
        _ = try? await s.call("POST", "/v1/box/\(i.id)/\(n.letter.uuidString)", body, headers: ["x-door": door.base64EncodedString()])
    }
    /// Locks a photo and stores it, once. After that only its address and key are sent.
    private func lend(_ file: UUID) async throws -> Blob {
        let (s, st, i) = try need(), k = file.uuidString
        if let b = st.data.blobs?[k], st.data.lent?.contains(k) == true { return b }
        guard let raw = st.raw(file) else { throw Trouble.refused(413, "That photo is missing.") }
        let key = SymmetricKey(size: .bits256), id = Server.hex(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
        let box = try ChaChaPoly.seal(raw, using: key, authenticating: Data(id.utf8)).combined
        try await s.call("PUT", "/v1/blob/\(id)", box, as: i, timeout: 180)
        let b = Blob(id: id, key: key.withUnsafeBytes { Data($0) })
        // Deleted while it was uploading.
        guard st.raw(file) != nil else { st.data.trash = (st.data.trash ?? []) + [id]; throw Trouble.refused(413, "That photo is gone.") }
        st.data.blobs = (st.data.blobs ?? [:]).merging([k: b]) { $1 }; st.data.lent = (st.data.lent ?? []) + [k]; return b
    }
    private func open(_ b: Blob) async throws -> Data {
        let (s, _, _) = try need()
        guard b.key.count == 32, b.id.count == 64, b.id.allSatisfy(\.isHexDigit) else { throw Trouble.refused(404, "") }
        let d = try await s.call("GET", "/v1/blob/\(b.id)", timeout: 180)
        guard let x = try? ChaChaPoly.open(ChaChaPoly.SealedBox(combined: d), using: .init(data: b.key), authenticating: Data(b.id.utf8))
        else {
            throw Trouble.refused(404, "")
        }
        return x
    }

    // MARK: Receiving
    /// While a new phone catches up, things arrive in any order. Changes to messages wait here until the messages are in.
    private var later: [(note: Note, chat: String, mine: Bool)]?
    private func collect(_ list: [Waiting]) async throws {
        let (s, st, i) = try need()
        func card(_ id: String) -> Data? { id == i.id ? i.card : st.card(of: id) ?? st.data.pending?.first { $0.id == id }?.card }
        for w in list where !stuck.contains(w.letter) {
            let path = "/v1/box/\(w.letter.uuidString)"
            let d: Data; do { d = try await s.call("GET", path, as: i, timeout: 180) } catch Trouble.refused(404, _) { continue }
            var reply: [String: Any] = [:]
            if let p = try? Wire.decode(Parcel.self, d), p.letter == w.letter, let (from, inside) = i.unwrap(p, card: card),
                var n = try? Wire.decode(Note.self, inside), n.kind.isLetter, !st.isBlocked(from)
            {
                n.letter = w.letter; if n.kind == .chat || n.kind == .touch { reply["keep"] = true }
                if later != nil, n.kind == .touch {
                    later?.append((n, from == i.id ? n.to ?? "" : from, from == i.id))
                } else if from == i.id {
                    if let to = n.to, st.isFriend(to) {
                        if n.kind == .touch { st.touched(n, in: to, mine: true) } else { st.hear(n, in: to, mine: true) }
                    }
                } else {
                    // Only somebody holding their key could have written this, so they've said yes.
                    if let p = st.data.pending?.first(where: { $0.id == from }), !st.isFriend(from) { st.befriend(p.card, p.name) }
                    shut[from] = nil
                    for (f, b) in n.pap?.blobs ?? [:] {
                        do { n.photos = (n.photos ?? [:]).merging([f: try await open(b)]) { $1 } } catch Trouble.refused(404, _) {}
                    }
                    guard st.receive(n, from: from, by: nil) else { stuck.insert(w.letter); continue }
                    if let r = i.receipt(w.letter) { reply["receipt"] = r.base64EncodedString() }
                }
            }
            try await s.call("DELETE", path, try JSONSerialization.data(withJSONObject: reply), as: i)
        }
        if !list.isEmpty { try await openDoors(); kick() }
    }
    private func receipts() async throws {
        let (s, st, _) = try need(), all = (st.data.posted ?? [:]).keys.sorted()
        for k in stride(from: 0, to: all.count, by: 200) {
            let r = try await s.json([Signed].self, "POST", "/v1/receipts", ["letters": Array(all[k..<min(all.count, k + 200)])])
            if !r.isEmpty { st.confirmed(r.map { Receipt(letter: $0.letter, sig: $0.sig) }) }
        }
    }

    // MARK: Backup
    /// Everything except chats and undeveloped film, locked with a key only your iPhones have.
    private func backUp(now: Bool = false) async throws {
        let (s, st, i) = try need(); guard st.data.joined, now || -savedAt.timeIntervalSinceNow > 60 else { return }
        for x in st.data.shots where x.stage == .printed && x.example != true { _ = try await lend(x.id) }
        for f in st.own.flatMap(\.files) + st.myFaces.compactMap({ $0 }) where st.raw(f) != nil {
            _ = try await lend(f)
        }
        var d = Store.withoutCast(st.data); d.chats = nil; d.held = nil; d.taken = nil;
        // The photo from the face check isn't backed up, not even locked. A new iPhone asks you to do the check again.
        if let p = d.portrait { d.blobs?[p.uuidString] = nil }; d.portrait = nil; d.faced = nil;
        d.shots = d.shots.filter { $0.stage == .printed && $0.example != true }
        d.mail = d.mail?.mapValues { $0.filter { $0.kind != .chat && $0.kind != .photo } }
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        guard let j = try? e.encode(d) else { return }; let h = Data(SHA256.hash(data: j)); guard h != saved else { return }
        try await s.call("PUT", "/v1/vault", try ChaChaPoly.seal(j, using: i.vaultKey).combined, as: i, timeout: 180); saved = h;
        savedAt = .now
    }
    #if DEBUG
        func forceBackup() { savedAt = .distantPast }
    #endif
    /// On a new iPhone, with the key back from iCloud Keychain: everything as it was.
    func bringBack() async throws -> Bool {
        let (s, st, i) = try need(), d: Data
        do { d = try await s.call("GET", "/v1/vault", as: i, timeout: 180) } catch Trouble.refused(404, _) { return false }
        guard let j = try? ChaChaPoly.open(ChaChaPoly.SealedBox(combined: d), using: i.vaultKey),
            var v = try? JSONDecoder().decode(Store.Saved.self, from: j)
        else { return false }
        v.joined = true; v.seeded = true; v.cast = true; v.seen = nil; st.restore(v); doors = ""
        // A month of chats, both sides.
        var after = ""; later = []; defer { later = nil }
        while true {
            let l = try await s.json([Waiting].self, "GET", "/v1/box?all=1" + (after.isEmpty ? "" : "&after=\(after)"), as: i)
            guard let end = l.last else { break }; try await collect(l); after = end.letter.uuidString
        }
        for t in (later ?? []).sorted(by: { ($0.note.date ?? .distantPast) < ($1.note.date ?? .distantPast) }) {
            st.touched(t.note, in: t.chat, mine: t.mine)
        }
        try await fetchMissing()
        // Friends' pictures aren't in the backup. Their phones send them again.
        for f in st.friends where f.card != nil { st.post([Letter(kind: .wave, ref: UUID())], to: f.id) }
        return true
    }
    /// Photos we know about but don't have, which only happens after moving to a new phone.
    private func fetchMissing() async throws {
        let (_, st, _) = try need()
        for (k, b) in st.data.blobs ?? [:] {
            guard let f = UUID(uuidString: k), st.raw(f) == nil else { continue }
            do { let d = try await open(b); _ = st.write(d, f, UIImage(data: d)) } catch Trouble.refused(404, _) { st.data.blobs?[k] = nil }
        }
    }

    // MARK: Being there
    /// Sealed like everything else, and the server forgets it in seconds.
    func tell(_ id: String, typing: Bool) {
        guard isOn, let (s, st, i) = try? need(), let card = st.card(of: id), let door = i.door(to: card, box: id) else { return }
        let l = UUID(), n = Note(kind: .here, letter: l, date: .now, text: typing ? "typing" : "")
        guard let d = try? Wire.encode(n), let p = i.wrap(d, letter: l, to: card), let body = try? Wire.encode(p) else { return }
        Task { _ = try? await s.call("POST", "/v1/here/\(id)", body, headers: ["x-door": door.base64EncodedString()], timeout: 8) }
    }
    /// Only while a chat is open.
    func listen(hold: Int = 20, once: Bool = false) async {
        while !Task.isCancelled {
            guard isOn, let (s, st, i) = try? need(),
                let l = try? await s.json([String].self, "GET", "/v1/here?wait=\(hold)", as: i, timeout: Double(hold) + 15)
            else { if once { return }; try? await Task.sleep(for: .seconds(4)); continue }
            for b in l {
                guard let d = Data(base64Encoded: b), let p = try? Wire.decode(Parcel.self, d),
                    let (from, inside) = i.unwrap(p, card: { st.card(of: $0) }),
                    let n = try? Wire.decode(Note.self, inside), n.kind == .here, let t = n.date, abs(t.timeIntervalSinceNow) < 90
                else { continue }
                st.arrived(from, typing: n.text == "typing")
            }
            if once { return }
        }
    }

    // MARK: Safety
    private func sendReports() async {
        guard let (s, st, i) = try? need() else { return }
        for r in st.data.reports ?? [] where r.sent != true {
            guard let whom = r.whom else { continue }
            var b: [String: Any] = ["about": whom, "reason": r.reason.rawValue, "words": "\(r.about): \(r.words ?? r.ref)"]
            if let u = r.photo.flatMap(st.image).flatMap({ Negative.save($0, side: 1600)?.0 }), let j = u.jpegData(compressionQuality: 0.8)
            {
                b["photo"] = j.base64EncodedString()
            }
            guard (try? await s.call("POST", "/v1/reports", try? JSONSerialization.data(withJSONObject: b), as: i)) != nil else { continue }
            if let k = st.data.reports?.firstIndex(where: { $0.id == r.id }) {
                st.data.reports?[k].sent = true; st.data.reports?[k].photo = nil
            }
            if let p = r.photo { st.erase(p) }
        }
    }
    /// Deletes the account, its photos, chats and backup from the server.
    func leave() async throws {
        let (s, _, i) = try need(); stop(); pushing?.cancel(); try await s.call("DELETE", "/v1/me", as: i); me = nil; asks = []; doors = "";
        saved = Data()
    }
}
