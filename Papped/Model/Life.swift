import SwiftUI

/// The things that make it feel like people are here: faces stuck on photos, who's typing, and what everyone just did.
extension String {
    /// One emoji and nothing else.
    var isEmoji: Bool { count == 1 && Message(text: self).isLoud }
}

/// A friend with your chat open right now.
struct Presence: Equatable { var until: Date; var typing: Bool }

extension Store {
    // MARK: Faces on photos
    /// One reaction for each person, the latest one.
    func stuck(on p: Pap) -> [Remark] { latest(remarks(on: p).filter { $0.re == nil }) }
    /// What people stuck on one comment.
    func stuck(to r: Remark, on p: Pap) -> [Remark] { latest(remarks(on: p).filter { $0.re == r.id }) }
    private func latest(_ r: [Remark]) -> [Remark] {
        var seen = Set<String>(); return r.reversed().filter { $0.text.isEmoji && seen.insert($0.byID + $0.by).inserted }.reversed()
    }
    /// Everything else people said.
    func said(on p: Pap) -> [Remark] { remarks(on: p).filter { !$0.text.isEmoji } }
    /// Comments, each with its answers under it.
    func threads(on p: Pap) -> [(top: Remark, answers: [Remark])] {
        let all = said(on: p), by = Dictionary(all.map { ($0.id, $0) }) { a, _ in a }
        // An answer to an answer belongs under the same comment.
        func root(_ r: Remark) -> UUID {
            var r = r, n = 0; while n < 20, let up = r.re.flatMap({ by[$0] }) { r = up; n += 1 }; return r.id
        }
        let roots = all.map { ($0, root($0)) }
        return roots.filter { $0.0.id == $0.1 }.map { t in (t.0, roots.filter { $0.1 == t.0.id && $0.0.id != t.0.id }.map(\.0)) }
    }
    func mine(on p: Pap) -> Remark? { stuck(on: p).last { $0.byID == identity.id } }
    /// Sticks your face on it with this emoji. The same one again takes it off.
    func stick(_ e: String, on p: Pap, re: UUID? = nil, spot: Remark.Spot? = nil) {
        guard e.isEmoji else { return }; let was = remarks(on: p).filter { $0.byID == identity.id && $0.text.isEmoji && $0.re == re }
        was.forEach(unsay); if spot != nil || was.last?.text != e || was.last?.art != nil { remark(e, on: p, re: re, spot: spot) }
    }
    /// The same with a sticker, or one of your moving pictures.
    func stick(_ f: Flip, on p: Pap, re: UUID? = nil, spot: Remark.Spot? = nil) {
        guard let d = art(f) else { return }
        remarks(on: p).filter { $0.byID == identity.id && $0.text.isEmoji && $0.re == re }.forEach(unsay)
        remark(Art.emoji, on: p, re: re, art: d, count: f.count, spot: spot)
    }
    /// The same one, somewhere else on the photo.
    func move(_ r: Remark, on p: Pap, to s: Remark.Spot) {
        guard r.byID == identity.id else { return }; let d = r.art?.file.flatMap(raw); unsay(r)
        remark(r.text, on: p, art: d, count: r.art?.count ?? 1, spot: s)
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

extension Remark {
    /// What the example people say to each other.
    static func examples(on p: Pap) -> [Remark] {
        let all: [String: [(String, String)]] = [
            "saree": [("Dev", "😂"), ("Kabir", "🔥"), ("Dev", "got you"), ("Neel", "frame this one")],
            "redcup": [("Aisha", "💀"), ("Aisha", "it was not one drink"), ("Kabir", "😭")],
            "trees": [("Aisha", "👀"), ("Dev", "already sent it to everyone")],
            "seaside": [("Aisha", "❤️"), ("Kabir", "that’s lunch"), ("Neel", "😂")],
            "hills": [("Dev", "🔥"), ("Aisha", "take me next time")], "shore": [("Aisha", "❤️"), ("Dev", "who is that")],
        ]
        return (all[p.asset ?? ""] ?? []).enumerated().map { i, r in
            let n = UInt8(i), k = p.id.uuid; let id = UUID(uuid: (k.15, n, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 9))
            return Remark(id: id, pap: p.id, byID: "", by: r.0, text: r.1, date: min(.now, p.date.addingTimeInterval(Double(i + 1) * 420)))
        }
    }
}
