import SwiftUI

/// The things that make it feel like people are here: faces stuck on photos, who's typing, and what everyone just did.
extension String {
    /// One emoji and nothing else.
    var isEmoji: Bool { count == 1 && Message(text: self).isLoud }
}

/// Somebody you know, and the last thing they did.
struct Moment: Identifiable, Equatable {
    enum To: Equatable { case chat, post(Pap) }
    var id: String { who }
    let who: String, words: String, date: Date, to: To
    var friend: Friend?, new = false
}
/// A friend with your chat open right now.
struct Presence: Equatable { var until: Date; var typing: Bool }

extension Store {
    // MARK: Faces on photos
    /// One reaction for each person, the latest one.
    func stuck(on p: Pap) -> [Remark] {
        var seen = Set<String>(); return remarks(on: p).reversed().filter { $0.text.isEmoji && seen.insert($0.byID + $0.by).inserted }.reversed()
    }
    /// Everything else people said.
    func said(on p: Pap) -> [Remark] { remarks(on: p).filter { !$0.text.isEmoji } }
    func mine(on p: Pap) -> Remark? { stuck(on: p).last { $0.byID == identity.id } }
    /// Sticks your face on it with this emoji. The same one again takes it off.
    func stick(_ e: String, on p: Pap) {
        guard e.isEmoji else { return }; let was = remarks(on: p).filter { $0.byID == identity.id && $0.text.isEmoji }
        was.forEach(unsay); if was.last?.text != e { remark(e, on: p) }
    }

    // MARK: What everyone's doing
    var moments: [Moment] {
        var out = friends.compactMap { f -> Moment? in
            let new = unread(f.id), m = chat(f.id).last { !$0.mine }, p = (data.paps ?? []).filter { $0.owner == f.id }.max { $0.date < $1.date }
            let r = own.flatMap { q in remarks(on: q).filter { $0.byID == f.id }.map { ($0, q) } }.max { $0.0.date < $1.0.date }
            if let h = present[f.id], h.until > .now { return Moment(who: f.name, words: h.typing ? "typing…" : "in your chat", date: h.until, to: .chat, friend: f, new: true) }
            if new > 0, let m { return Moment(who: f.name, words: m.short, date: m.date, to: .chat, friend: f, new: true) }
            let week = Date.now.addingTimeInterval(-7 * 86400)
            if let r, r.0.date > (p?.date ?? week) { return Moment(who: f.name, words: r.0.text.isEmoji ? "\(r.0.text) your photo" : r.0.text, date: r.0.date, to: .post(r.1), friend: f) }
            if let p, p.date > week { return Moment(who: f.name, words: p.text?.isEmpty == false ? p.text! : "new photo", date: p.date, to: .post(p), friend: f) }
            return Moment(who: f.name, words: "say hi", date: f.since, to: .chat, friend: f)
        }
        if examples, friends.count < 3 {
            let have = Set(out.map(\.who)); var seen = have
            out += Pap.examples(data.night ?? .now).filter { seen.insert($0.who).inserted }.compactMap { p in
                guard let r = Remark.examples(on: p).first(where: { $0.by != p.who }) else { return nil }
                return Moment(who: p.who, words: Pap.exampleWords[p.asset ?? ""] ?? r.text, date: p.date, to: .post(p))
            }
        }
        return out.sorted { ($0.new ? 1 : 0, $0.date) > ($1.new ? 1 : 0, $1.date) }
    }

    // MARK: Emoji
    /// Five to reach for, with ones you've picked yourself first.
    var quickMarks: [String] { Array(((data.marks ?? []) + Message.choices.filter { data.marks?.contains($0) != true }).prefix(5)) }
    func used(_ e: String) { if e.isEmoji, !quickMarks.contains(e) { data.marks = Array(([e] + (data.marks ?? [])).prefix(5)) } }

    // MARK: Being there
    func arrived(_ id: String, typing: Bool) {
        guard isFriend(id) else { return }; let p = Presence(until: .now.addingTimeInterval(9), typing: typing)
        withAnimation(.spring(duration: 0.5)) { present[id] = p }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(9.2)); if present[id] == p { withAnimation(.spring(duration: 0.5)) { present[id] = nil } }
        }
    }
    func isHere(_ id: String) -> Presence? { present[id].flatMap { $0.until > .now ? $0 : nil } }
}

extension Friend {
    /// Somebody to try chat with before anyone you know is here. Nothing you send goes anywhere.
    static let example = Friend(id: "example", name: "Aisha")
}
extension Message {
    static func examples(_ now: Date) -> [Message] {
        var a = Message(text: "ok who took this one", date: now.addingTimeInterval(-3000), mine: false); a.marks = ["them": "💀"]
        return [
            a, Message(text: "I'm an example, so nothing you write goes anywhere. Hold a message, tap it twice, pull it sideways.", date: now.addingTimeInterval(-2900), mine: false),
            Message(text: "👀", date: now.addingTimeInterval(-2800), mine: false),
        ]
    }
}
extension Pap {
    static let exampleWords = ["saree": "I was mid bite.", "redcup": "it was one drink", "trees": "do NOT post this", "seaside": "breakfast at 2pm", "hills": "worth the 5am", "shore": "didn't know you were there"]
}
extension Remark {
    /// What the example people say to each other.
    static func examples(on p: Pap) -> [Remark] {
        let all: [String: [(String, String)]] = [
            "saree": [("Dev", "😂"), ("Kabir", "🔥"), ("Dev", "got you"), ("Neel", "frame this one")],
            "redcup": [("Aisha", "💀"), ("Aisha", "it was not one drink"), ("Kabir", "😭")],
            "trees": [("Aisha", "👀"), ("Dev", "already sent it to everyone")],
            "seaside": [("Aisha", "❤️"), ("Kabir", "that's lunch"), ("Neel", "😂")],
            "hills": [("Dev", "🔥"), ("Aisha", "take me next time")], "shore": [("Aisha", "❤️"), ("Dev", "who is that")],
        ]
        return (all[p.asset ?? ""] ?? []).enumerated().map { i, r in
            let n = UInt8(i), k = p.id.uuid; let id = UUID(uuid: (k.15, n, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 9))
            return Remark(id: id, pap: p.id, byID: "", by: r.0, text: r.1, date: min(.now, p.date.addingTimeInterval(Double(i + 1) * 420)))
        }
    }
}
