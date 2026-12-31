import UIKit

/// Everything a chat can do besides words: photos, your face as a sticker, reactions, replies, changing your mind.
extension Message {
    static let choices = ["❤️", "😂", "😭", "🔥", "💀", "👀"]
    /// One line, for lists and replies.
    var short: String {
        !text.isEmpty
            ? text
            : flip?.sticker == true
                ? "Sticker" : flip != nil ? (mine ? "You sent your face" : "Sent their face") : file != nil ? "Photo" : ""
    }
    /// The sticker in a reaction, if it's one: "#", the file it's in on this phone, and how many frames it has.
    static func art(_ mark: String?) -> Flip? {
        guard let p = mark?.split(separator: "."), p.count == 2, p[0].first == "#", let id = UUID(uuidString: String(p[0].dropFirst())),
            let n = Int(p[1]),
            (1...Flip.most).contains(n)
        else { return nil }
        return Flip(cut: id, count: n, back: .none, sticker: true)
    }
    /// One to three emoji and nothing else, which are shown big.
    var isLoud: Bool {
        let t = text.trimmed
        return (1...3).contains(t.count)
            && t.allSatisfy { c in
                c.unicodeScalars.first.map { $0.properties.isEmojiPresentation || $0.properties.isEmoji && c.unicodeScalars.count > 1 }
                    == true
            }
    }
}

extension Store {
    private func change(_ id: String, _ m: UUID, _ f: (inout Message) -> Void) {
        guard var c = data.chats?[id], let i = c.firstIndex(where: { $0.id == m }) else { return }
        f(&c[i]); if c[i] != data.chats?[id]?[i] { data.chats?[id] = c }
    }
    /// Words, and a photo or sticker if there is one.
    func say(
        _ text: String, to id: String, about: UUID? = nil, photo: Data? = nil, flip: Flip? = nil, reply: UUID? = nil, quote: String? = nil
    ) {
        let t = String(text.trimmed.prefix(4000)); guard isFriend(id), !t.isEmpty || photo != nil else { return }
        var m = Message(text: t, pap: about); m.reply = reply; m.flip = flip; m.quote = quote.map { String($0.prefix(Now.most)) }
        if let photo {
            let f = UUID(); guard write(photo, f) else { return }; m.file = f
            if let b = flip?.back { m.flip?.cut = b == .room ? nil : f; m.flip?.room = b == .room ? f : nil }
        }
        var d = data
        d.chats = (d.chats ?? [:]).merging([id: [m]]) { $0 + $1 }
        d.mail = (d.mail ?? [:]).merging([id: [Letter(kind: .chat, ref: m.id)]]) { $0 + $1 }
        d.read = (d.read ?? [:]).merging([id: .now]) { $1 }; data = d
    }
    func send(_ u: UIImage, to id: String, reply: UUID? = nil) {
        if let (_, d) = Negative.save(u, side: 1800) { say("", to: id, photo: d, reply: reply) }
    }
    func send(_ f: Flip, to id: String, reply: UUID? = nil) {
        guard let d = f.file.flatMap(raw) else { return };
        say(
            "", to: id, photo: d,
            flip: Flip(
                count: f.count, back: f.sticker == true || f.back == .room || Flip.Back.papers.contains(f.back) ? f.back : .of(data.name),
                live: f.live, sticker: f.sticker), reply: reply)
    }
    /// The same thing to somebody else. It doesn't say where it came from.
    func forward(_ m: Message, to id: String) { say(m.text, to: id, about: m.pap, photo: m.file.flatMap(raw), flip: m.flip) }
    /// The same mark twice takes it off.
    func mark(_ m: Message, _ e: String, in id: String) {
        let was = m.marks?["me"], new = was == e ? "" : e; if new != was { Message.art(was)?.cut.map(erase) }
        change(id, m.id) { $0.marks = ($0.marks ?? [:]).merging(["me": new]) { $1 }.filter { !$0.value.isEmpty } }
        touch(id, m.id, "mark:" + new, replacing: "mark:")
    }
    /// A sticker, or a moving picture of you, stuck on a message.
    func mark(_ m: Message, _ f: Flip, in id: String) {
        guard let d = art(f) else { return }; let new = UUID(); if write(d, new) { mark(m, "#\(new.uuidString).\(f.count)", in: id) }
    }
    /// A copy to stick on something. Moving ones are made smaller, because everyone gets one.
    func art(_ f: Flip) -> Data? {
        guard let d = f.file.flatMap(raw) else { return nil }; return f.count > 1 ? Flip.lighter(d, count: f.count) ?? d : d
    }
    func reword(_ m: Message, _ text: String, in id: String) {
        let t = String(text.trimmed.prefix(4000)); guard m.mine, !t.isEmpty, t != m.text else { return }
        change(id, m.id) {
            $0.text = t; $0.edited = true
        }
        // Not gone yet, so it simply leaves with the new words.
        if !untouched(id, m.id) { touch(id, m.id, "edit:" + t, replacing: "edit:") }
    }
    /// Takes it off both phones, wherever it is by now.
    func unsend(_ m: Message, in id: String) {
        guard m.mine else { return }; let still = untouched(id, m.id); forget(m, in: id)
        data.mail?[id]?.removeAll { $0.ref == m.id }
        if !still { post([Letter(kind: .touch, ref: m.id, text: "unsend")], to: id) }
    }
    /// Only from this phone.
    func forget(_ m: Message, in id: String) { data.chats?[id]?.removeAll { $0.id == m.id }; files(m).forEach(erase) }
    private func files(_ m: Message) -> [UUID] { [m.file].compactMap { $0 } + (m.marks ?? [:]).values.compactMap { Message.art($0)?.cut } }
    private func untouched(_ id: String, _ m: UUID) -> Bool {
        waitingFor(id).contains {
            $0.kind == .chat && $0.ref == m && !hasLeft($0)
        }
    }
    private func touch(_ id: String, _ m: UUID, _ text: String, replacing k: String) {
        let left = Set((data.mail?[id] ?? []).filter(hasLeft).map(\.id))
        data.mail?[id]?.removeAll { $0.kind == .touch && $0.ref == m && $0.text.hasPrefix(k) && !left.contains($0.id) }
        post([Letter(kind: .touch, ref: m, text: text)], to: id)
    }

    // MARK: Arriving
    /// A message from a friend, or a copy of one of yours when you've moved to a new phone.
    func hear(_ n: Note, in id: String, mine: Bool) {
        guard var m = n.message, m.text.count <= 4000, !chat(id).contains(where: { $0.id == m.id }), data.unsent?.contains(m.id) != true
        else { return }
        m.mine = mine; m.date = m.date.past; m.got = mine ? nil : .now; m.marks = nil; m.flip = m.flip?.sane; m.file = nil;
        m.quote = m.quote.map { String($0.prefix(Now.most)) }
        if let d = n.jpeg {
            let new = UUID()
            if let f = m.flip {
                guard Flip.frames(d, count: f.count, small: true) != nil, write(d, new) else { return }; m.file = new
                m.flip?.cut = f.back == .room ? nil : new; m.flip?.room = f.back == .room ? new : nil
            } else {
                guard d.count < 12_000_000, let u = UIImage(data: d), max(u.size.width, u.size.height) <= 4000, write(d, new, u) else {
                    return
                }; m.file = new
            }
        } else {
            m.flip = nil
        }
        guard !m.text.isEmpty || m.file != nil else { return }
        data.chats = (data.chats ?? [:]).merging([id: [m]]) { ($0 + $1).sorted { $0.date < $1.date } }
    }
    func touched(_ n: Note, in id: String, mine: Bool) {
        guard let r = n.ref, let t = n.text, t.count <= 4100 else { return }; let m = chat(id).first { $0.id == r }
        if t.hasPrefix("mark:") {
            var e = String(t.dropFirst(5)); let side = mine ? "me" : "them"
            if let a = Message.art(e) {
                let new = UUID();
                guard m != nil, let d = n.jpeg, Flip.frames(d, count: a.count, small: true) != nil, write(d, new) else { return }
                e = "#\(new.uuidString).\(a.count)"
            }
            guard e.isEmpty || e == "face" || e.isEmoji || Message.art(e) != nil else { return };
            Message.art(m?.marks?[side])?.cut.map(erase)
            change(id, r) { $0.marks = ($0.marks ?? [:]).merging([side: e]) { $1 }.filter { !$0.value.isEmpty } }
        } else if t.hasPrefix("edit:"), m?.mine == mine, t.count > 5 {
            change(id, r) {
                $0.text = String(t.dropFirst(5)); $0.edited = true
            }
        } else if t == "unsend" {
            // It can overtake the message itself, when a friend is carrying one of them.
            if let m { if m.mine == mine { forget(m, in: id) } } else { data.unsent = Array(((data.unsent ?? []) + [r]).suffix(500)) }
        }
    }
    func chatFiles(_ id: String) -> [UUID] { chat(id).flatMap(files) }

    // MARK: Your pictures
    static let faces = 8
    func choose(_ f: Flip) {
        guard let i = data.flips?.firstIndex(of: f) else { return }; var d = data; d.flips?.remove(at: i);
        if let o = d.flip { d.flips?.insert(o, at: 0) }
        d.flip = f; data = d
    }
    func drop(_ f: Flip) {
        [f.cut, f.room].compactMap { $0 }.forEach(scrap); data.flips?.removeAll { $0 == f }
        if data.flip == f { data.flip = data.flips?.first; if data.flip != nil { data.flips?.removeFirst() } }
    }
}
