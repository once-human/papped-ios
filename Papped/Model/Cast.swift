import SwiftUI

/// The example people. They're ordinary friends with no key, so nothing meant for them ever leaves this phone, and they answer back,
/// so everything can be tried before anyone you know is here.
///
/// They read the same queue of letters that Nearby and Online empty.
enum Cast {
    static let mark = "example-"
    static func id(_ n: String) -> String { mark + n.lowercased() }
    /// Name, username, how many people have papped them, how many they've caught, and the photo they're cut out of.
    static let people: [(name: String, user: String, papped: Int, caught: Int, face: String?, back: Flip.Back)] = [
        ("Aisha", "aishaaa", 14, 9, "saree", .none), ("Dev", "devdoesnt", 8, 3, "redcup", .yellow),
        ("Kabir", "kabir.jpg", 21, 17, nil, .blue),
        ("Meera", "meerakat", 11, 6, nil, .red), ("Tara", "tarmac", 5, 12, nil, .blue), ("Neel", "neelpolish", 3, 1, nil, .pink),
        ("Zoya", "zoyaaah", 16, 8, nil, .yellow),
    ]
    /// Who, taken by whom (nobody means they posted it), the photos, how many hours ago, and the words.
    static let posts: [(who: String, by: String, pics: [String], ago: Double, text: String, with: [String])] = [
        ("Aisha", "Meera", ["saree"], 0.6, "", []),
        ("Tara", "", ["thali", "tikki"], 2, "third plate. no regrets", ["Meera"]),
        ("Dev", "Kabir", ["redcup"], 5, "", []),
        ("Meera", "", ["petals"], 9, "found this on the floor and now it’s my whole personality", []),
        ("Kabir", "Aisha", ["trees"], 20, "", []),
        ("Zoya", "", ["street", "market", "gate"], 27, "got lost on purpose", ["Aisha", "Neel"]),
        ("Dev", "Tara", ["seaside"], 31, "", []), ("Neel", "Meera", ["hills"], 50, "", []),
        ("Tara", "", ["pizza"], 55, "Dev said he wasn’t hungry", ["Dev"]), ("Kabir", "Zoya", ["shore"], 74, "", []),
    ]
    /// One night they were all at: who, by whom, the photo, and how many minutes before midnight.
    static let night: [(who: String, by: String, pic: String, before: Double, text: String)] = [
        ("Zoya", "", "drinks", 190, "first round’s on Dev"), ("Kabir", "Aisha", "flare", 125, ""),
        ("Aisha", "", "crowd", 80, "we’re at the back left"), ("Meera", "", "stage", 34, "I can’t feel my ears"),
    ]
    /// What they're up to, how many hours ago, and a photo if there is one.
    static let nows: [(String, String, Double, String?)] = [
        ("Kabir", "who has a type c charger. urgent", 0.3, nil), ("Aisha", "third chai. no regrets yet", 1.1, "thali"),
        ("Zoya", "is it raining where you are too", 2.4, nil), ("Dev", "do not ask me about last night", 4, "redcup"),
        ("Tara", "🎧 Fred again, on repeat", 6, nil),
    ]
    /// Answers to comments, and what people stuck on them: the photo, the comment, who, and what.
    static let answers: [(String, String, String, String)] = [
        ("saree", "got you", "Aisha", "delete this or I swear"), ("saree", "got you", "Kabir", "😂"),
        ("saree", "frame this one", "Meera", "already did"),
        ("saree", "frame this one", "Aisha", "❤️"), ("redcup", "it was not one drink", "Dev", "it was a big one"),
        ("redcup", "it was not one drink", "Kabir", "💀"),
        ("thali", "not telling you", "Kabir", "I’ll find it myself"), ("thali", "where is this", "Dev", "👀"),
        ("pizza", "I had ONE slice", "Tara", "one slice of each"),
        ("hills", "take me next time", "Neel", "you said that last time"),
        // Friends of theirs, who you don't know yet.
        ("saree", "frame this one", "Ishaan", "this should be a poster"),
        ("redcup", "it was not one drink", "Ishaan", "I was there. it was four"),
        ("pizza", "I had ONE slice", "Ananya", "he had mine as well"),
        ("street", "you were 10 minutes from home", "Ananya", "she does this every week"),
    ]
    static let said: [String: [(String, String)]] = [
        "saree": [("Dev", "😂"), ("Kabir", "🔥"), ("Dev", "got you"), ("Neel", "frame this one")],
        "thali": [("Dev", "🤤"), ("Kabir", "where is this"), ("Tara", "not telling you")],
        "redcup": [("Aisha", "💀"), ("Aisha", "it was not one drink"), ("Kabir", "😭")], "petals": [("Zoya", "❤️"), ("Neel", "ok poet")],
        "trees": [("Aisha", "👀"), ("Dev", "already sent it to everyone")], "street": [("Neel", "you were 10 minutes from home")],
        "seaside": [("Aisha", "❤️"), ("Kabir", "that’s lunch"), ("Neel", "😂")], "hills": [("Dev", "🔥"), ("Aisha", "take me next time")],
        "pizza": [("Dev", "I had ONE slice"), ("Meera", "💀")], "shore": [("Aisha", "❤️"), ("Dev", "who is that")],
    ]
}
extension Friend {
    var isExample: Bool { id.hasPrefix(Cast.mark) }
    /// Things can be sent to them. Friends from before phones had keys have to be added again first.
    var reachable: Bool { card != nil || isExample }
}

extension Store {
    var hasCast: Bool { friends.contains(where: \.isExample) }

    // MARK: Arriving and leaving
    /// Brings the example people in, with their photos, chats and an article. Everything is a real file, so every button works on it.
    func bringCast(now: Date = .now) {
        guard !hasCast else { return }
        func ago(_ h: Double) -> Date { now.addingTimeInterval(-h * 3600) }
        func file(_ a: String, side: CGFloat = 1600) -> UUID? {
            guard let u = UIImage(named: a), let (flat, d) = Negative.save(u, side: side) else { return nil }
            let id = UUID(); return write(d, id, flat) ? id : nil
        }
        var d = data; d.examples = true; d.cast = true
        d.friends =
            (d.friends ?? [])
            + Cast.people.map { p in
                var f = Friend(id: Cast.id(p.name), name: p.name, since: ago(24 * 40)); f.username = p.user; f.papped = p.papped;
                f.caught = p.caught; f.faced = ago(24 * 41); return f
            }
        var paps: [Pap] = [], remarks: [Remark] = []
        for x in Cast.posts {
            let files = x.pics.compactMap { file($0) }; guard let first = files.first else { continue }
            var p = Pap(id: UUID(), who: x.who, owner: Cast.id(x.who), by: x.by, date: ago(x.ago), file: first)
            if let old = Pap.examples(now).first(where: { $0.asset == x.pics[0] }) { p.x = old.x; p.y = old.y }
            p.more = files.count > 1 ? Array(files.dropFirst()) : nil; p.text = x.text.isEmpty ? nil : x.text; p.taken = !x.by.isEmpty
            p.tags = x.with.map { Named(id: Cast.id($0), name: $0, ok: true) }; paps.append(p)
            for (i, r) in (Cast.said[x.pics[0]] ?? []).enumerated() {
                remarks.append(
                    Remark(pap: p.id, byID: Cast.id(r.0), by: r.0, text: r.1, date: p.date.addingTimeInterval(Double(i + 1) * x.ago * 400)))
            }
        }
        let midnight = Calendar.current.startOfDay(for: now)
        for x in Cast.night {
            guard let i = file(x.pic) else { continue }
            var p = Pap(
                id: UUID(), who: x.who, owner: Cast.id(x.who), by: x.by, date: midnight.addingTimeInterval(-x.before * 60), file: i);
            p.text = x.text.isEmpty ? nil : x.text; p.taken = !x.by.isEmpty; paps.append(p)
        }
        // Neel thinks you're in one of his, so there's a name to say yes or no to.
        if let f = file("hiding") {
            var p = Pap(id: UUID(), who: "Neel", owner: Cast.id("Neel"), by: "", date: ago(3.2), file: f);
            p.text = "is this who I think it is"
            paps.append(p); d.asks = (d.asks ?? []) + [Ask(pap: p.id, from: Cast.id("Neel"))]
        }
        d.paps = (d.paps ?? []) + paps; d.remarks = (d.remarks ?? []) + remarks

        func m(_ t: String, _ min: Double, _ mine: Bool = false, _ marks: [String: String]? = nil, reply: UUID? = nil, pap: UUID? = nil)
            -> Message
        { Message(text: t, date: now.addingTimeInterval(-min * 60), mine: mine, pap: pap, reply: reply, marks: marks) }
        let which = m("wait which one", 64), dev = paps.first { $0.who == "Dev" }?.id
        var photo = m("", 58); photo.file = file("keys", side: 1200)
        var chats = d.chats ?? [:]
        chats[Cast.id("Aisha")] = [
            m("I’m one of the example people. I live on your phone and nothing you send me goes anywhere.", 70),
            m("so say whatever", 69, false, ["me": "😂"]), m("ok did you see the photo", 66, true), which,
            m("the one where you’re mid bite", 61, true, ["them": "💀"], reply: which.id), m("delete it", 4), m("👀", 3),
        ]
        chats[Cast.id("Kabir")] = [
            m("found your keys", 59), photo, m("where were they", 50, true), m("in the fridge", 49, false, ["me": "😭"]), m("🔥🔥", 48, true),
        ]
        chats[Cast.id("Dev")] = [m("this one’s going on the wall", 200, true, nil, pap: dev), m("it was ONE drink", 190)]
        chats[Cast.id("Zoya")] = [
            m("are you coming saturday", 1500), m("only if there’s food", 1490, true, ["them": "❤️"]), m("there’s always food", 1480),
        ]
        chats[Cast.id("Meera")] = [m("Sunday?", 2900, true), m("sunday.", 2890)]
        d.chats = chats
        var read = d.read ?? [:]; for n in ["Kabir", "Dev", "Meera"] { read[Cast.id(n)] = now }; read[Cast.id("Zoya")] = ago(24.2);
        read[Cast.id("Aisha")] = now.addingTimeInterval(-600); d.read = read

        var a = Article.example; a.id = UUID(); a.isExample = false; a.ownerID = Cast.id("Meera"); a.owner = "Meera"; a.masthead = "Meera";
        a.date = ago(26); a.pappedBy = 11; a.caught = 6; d.issues = (d.issues ?? []) + [a]
        // They've been looking at yours, too.
        let yours = d.shots.filter { $0.ofMe && $0.stage == .printed }.map(\.id) + (d.own ?? []).map(\.id)
        for id in yours.suffix(3) {
            d.remarks =
                (d.remarks ?? [])
                + [("Aisha", "❤️"), ("Dev", "😂"), ("Zoya", "who took this, it’s so good")].enumerated().map { i, r in
                    Remark(pap: id, byID: Cast.id(r.0), by: r.0, text: r.1, date: now.addingTimeInterval(Double(i) * 60 - 1200))
                }
        }
        // One old photo, so there's something to look back at.
        if !data.shots.contains(where: { $0.date < ago(28 * 24) }), let u = UIImage(named: "seaside"),
            let j = Negative.save(u, side: 1600)?.1
        {
            var s = Shot(who: "Kabir", by: data.name, date: ago(35 * 24), stage: .printed, example: true); s.whoID = Cast.id("Kabir")
            if write(j, s.id) { d.shots = data.shots + [s] }
        }
        data = d; answerCast(); freshenNows(now: now)
        if let f = friend(named: "Zoya") { tell(.said, f, on: yours.last, "who took this, it’s so good") }
    }
    func dropCast() {
        data.news?.removeAll { $0.who.hasPrefix(Cast.mark) }
        friends.filter(\.isExample).forEach(unfriend)
        var d = data; func theirs(_ id: String) -> Bool { id.hasPrefix(Cast.mark) }
        d.answered = nil; d.remarks?.removeAll { theirs($0.byID) };
        d.mail = d.mail?.filter { !theirs($0.key) }; d.read = d.read?.filter { !theirs($0.key) }; d.pleas = nil
        for i in (d.own ?? []).indices { d.own?[i].tags?.removeAll { theirs($0.id) } }
        data = d
    }
    /// Answers under their comments. Once.
    private func answerCast() {
        guard data.answered != true else { return }; data.answered = true; var new: [Remark] = []
        for (a, words, who, t) in Cast.answers {
            guard let n = Cast.posts.first(where: { $0.pics[0] == a }),
                let p = (data.paps ?? []).first(where: { $0.owner == Cast.id(n.who) && ($0.text ?? "") == n.text }),
                let c = data.remarks?.first(where: { $0.pap == p.id && $0.text == words && $0.re == nil })
            else { continue }
            var r = Remark(pap: p.id, byID: Cast.id(who), by: who, text: t, date: c.date.addingTimeInterval(240)); r.re = c.id;
            new.append(r)
        }
        data.remarks = (data.remarks ?? []) + new
    }
    /// They always have something to say, every day.
    private func freshenNows(now: Date) {
        for (n, t, ago, a) in Cast.nows {
            guard let i = data.friends?.firstIndex(where: { $0.id == Cast.id(n) }), data.friends?[i].now?.isOn != true else { continue }
            var w = Now(text: t, date: now.addingTimeInterval(-ago * 3600)); data.friends?[i].now?.file.map(erase)
            if let a, let u = UIImage(named: a), let (flat, d) = Negative.save(u, side: 1200) {
                let f = UUID(); if write(d, f, flat) { w.file = f }
            }
            data.friends?[i].now = w
        }
    }
    /// They never go stale: when you've been away, their latest photos move up to today.
    func freshenCast(now: Date = .now) {
        guard hasCast else { return }; answerCast(); freshenNows(now: now)
        guard let last = (data.paps ?? []).filter({ $0.owner.hasPrefix(Cast.mark) }).map(\.date).max(),
            case let by = now.timeIntervalSince(last) - 2400, by > 14 * 3600
        else { return }
        var d = data
        let ids = Set((d.paps ?? []).filter { $0.owner.hasPrefix(Cast.mark) }.map(\.id))
        // A night moves by whole days, so it's still a night.
        let days = (by / 86400).rounded(.down) * 86400,
            late = Set((d.paps ?? []).filter { ids.contains($0.id) && Evening.night($0.date) != nil }.map(\.id))
        for i in (d.paps ?? []).indices where ids.contains(d.paps![i].id) {
            let move = late.contains(d.paps![i].id) ? days : by; d.paps?[i].date += move
        }
        d.remarks = d.remarks?.map { r in
            var r = r; if ids.contains(r.pap) { r.date = min(now, r.date + (late.contains(r.pap) ? days : by)) }; return r
        }
        data = d
    }
    /// What gets backed up is only ever real.
    static func withoutCast(_ s: Saved) -> Saved {
        var d = s; func ex(_ id: String) -> Bool { id.hasPrefix(Cast.mark) };
        guard d.friends?.contains(where: \.isExample) == true else { return d }
        let gone = Set((d.paps ?? []).filter { ex($0.owner) }.map(\.id))
        d.friends?.removeAll(where: \.isExample); d.paps?.removeAll { ex($0.owner) }; d.issues?.removeAll { ex($0.ownerID) }
        d.remarks?.removeAll { ex($0.byID) || gone.contains($0.pap) }; d.asks?.removeAll { ex($0.from) };
        d.mail = d.mail?.filter { !ex($0.key) }
        d.read = d.read?.filter { !ex($0.key) }; d.cast = nil
        for i in (d.own ?? []).indices { d.own?[i].tags?.removeAll { ex($0.id) } }
        return d
    }

    // MARK: Answering
    /// Takes whatever is waiting for them, and says what each of them does about it.
    func cues() -> [(Friend, Note, typing: Bool)] {
        var out: [(Friend, Note, typing: Bool)] = [], d = data; var done = false
        for f in friends where f.isExample {
            guard let l = d.mail?[f.id], !l.isEmpty else { continue }; done = true; d.mail?[f.id] = nil
            func say(_ t: String) { out.append((f, Note(kind: .chat, message: Message(text: t, date: .now)), true)) }
            for x in l.suffix(4) {
                switch x.kind {
                case .chat:
                    guard let m = chat(f.id).first(where: { $0.id == x.ref }), x == l.last(where: { $0.kind == .chat }) else { continue }
                    if Int(m.id.uuid.0) % 3 == 0 || m.isLoud {
                        out.append((f, Note(kind: .touch, ref: m.id, text: "mark:" + (["❤️", "😂", "💀", "🔥"][Int(m.id.uuid.1) % 4])), false))
                    }
                    say(Self.line(to: m))
                case .pap:
                    guard pap(x.ref) != nil else { continue }
                    let k = Int(x.ref.uuid.2) + f.name.count
                    if k % 3 != 0 { out.append((f, remark(f, x.ref, ["❤️", "🔥", "😭", "👀", "😂"][k % 5]), false)) }
                    if k % 4 == 1 {
                        out.append(
                            (f, remark(f, x.ref, ["wait this is so good", "who took this", "send me this right now"][k % 3]), false))
                    }
                case .ask: out.append((f, Note(kind: .answer, ref: x.ref, text: "yes"), false))
                case .remark:
                    guard let r = data.remarks?.first(where: { $0.id == x.ref }), r.byID == identity.id, !r.text.isEmoji,
                        let p = pap(r.pap), p.owner == f.id
                    else { continue }
                    // They answer you under your own words, and like them first.
                    var a = remark(f, p.id, ["stop", "you’re next", "I know", "says you"][Int(r.id.uuid.3) % 4]), b = remark(f, p.id, "❤️")
                    a.remark?.re = r.re ?? r.id; b.remark?.re = r.id; out.append((f, b, false)); out.append((f, a, false))
                case .answer:
                    // You said it's you, so your name goes on their photo.
                    if x.text == "yes", let i = d.paps?.firstIndex(where: { $0.id == x.ref }) {
                        let t = (d.paps?[i].tags ?? []).filter { $0.id != identity.id }
                        d.paps?[i].tags = t + [Named(id: identity.id, name: data.name, ok: true)]
                    }
                case .photo:
                    // They keep it, so it comes back as a post of theirs that you took.
                    guard let s = data.shots.first(where: { $0.id == x.ref }), let j = raw(x.ref) else { continue }
                    out.append(
                        (
                            f,
                            Note(
                                kind: .pap, jpeg: j,
                                pap: Pap(id: UUID(), who: f.name, owner: f.id, by: data.name, byID: identity.id, date: s.date, taken: true)),
                            false
                        ));
                    say(["WHEN did you take this", "ok that one’s going up", "I look SO tired"][Int(x.ref.uuid.5) % 3])
                case .issue: say("ok I read the whole thing")
                default: break
                }
            }
        }
        if done { data = d }; return out
    }
    private func remark(_ f: Friend, _ p: UUID, _ t: String) -> Note {
        Note(kind: .remark, remark: Remark(pap: p, byID: f.id, by: f.name, text: t))
    }
    private static func line(to m: Message) -> String {
        let k = Int(m.id.uuid.4), t = m.text.lowercased(); func one(_ a: [String]) -> String { a[k % a.count] }
        if m.flip?.sticker == true { return one(["I need this one", "make me one", "😭😭"]) }
        if m.flip != nil { return one(["your FACE", "hahaha", "do it again"]) }
        if m.file != nil { return one(["frame it", "who took this", "ok this is going on my wall"]) }
        if m.isLoud { return one(["😂", "👀", "real"]) }
        if ["hi", "hey", "hello", "yo", "hii", "sup"].contains(t) { return one(["hiii", "hey you", "finally"]) }
        if t.hasSuffix("?") { return one(["obviously", "absolutely not", "ask Kabir", "give me ten minutes"]) }
        return one(["no way", "hahaha ok", "you’re not serious", "tell me everything", "I’m screenshotting this", "say less"])
    }
    /// They have no key to sign with, so their comments are written in directly.
    func hearCast(_ n: Note, from f: Friend) {
        if let r = n.remark, pap(r.pap) != nil {
            data.remarks = (data.remarks ?? []) + [r]; heard(of: r, from: f)
        } else if n.kind == .pap {
            take(n, from: f.id, by: nil)
        } else {
            var n = n; n.message?.date = .now; newArrival(n, from: f)
        }
    }
}
