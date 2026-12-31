import UIKit

/// Something a friend did for you while you were away. Shown once at the top of Home, then gone. It's never a number to chase.
struct News: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case kept, said, stuck, answered, named, pulled, joined }
    var id = UUID(); var kind: Kind; var who: String; var name: String
    /// The post it's about, if it's still there, and what they said.
    var pap: UUID?, text = "", date = Date()
}

/// From the camera to the person in the photo. A photo goes nowhere until you say who's in it.
extension Store {
    // MARK: Who's this?
    /// Yes, this is them. It leaves after a moment, so there's still time to change your mind.
    /// A photo with two friends in it is given to each of them. The answer is the photo that's on its way to this one.
    @discardableResult func give(_ id: UUID, to f: Friend) -> UUID? {
        guard let i = data.shots.firstIndex(where: { $0.id == id }) else { return nil }
        if let w = data.shots[i].whoID, w != f.id {
            var s = data.shots[i]; s.id = UUID(); s.who = f.name; s.whoID = f.id; s.extra = true
            guard
                (try? FileManager.default.copyItem(at: dir.appending(path: id.uuidString + ".jpg"), to: dir.appending(path: s.file))) != nil
            else { full = true; return nil }
            data.shots.append(s); hold(s.id); return s.id
        }
        data.shots[i].who = f.name; data.shots[i].whoID = f.id; hold(id); return id
    }
    private func hold(_ id: UUID) { if data.about?.contains(id) != true { data.about = (data.about ?? []) + [id] } }
    /// Changed your mind before it left.
    func takeBack(_ ids: [UUID]) {
        for id in ids {
            guard data.about?.contains(id) == true, let i = data.shots.firstIndex(where: { $0.id == id }) else { continue }
            data.about?.removeAll { $0 == id }
            if data.shots[i].extra == true { remove(data.shots[i]) } else { data.shots[i].who = Self.nobody; data.shots[i].whoID = nil }
        }
    }
    /// Off it goes. Also run when the app opens, in case it was closed in those few seconds.
    func sendHeld() {
        guard let ids = data.about, !ids.isEmpty else { return }; data.about = nil
        // Still undeveloped ones go when they come out of the darkroom.
        queue(Set(data.shots.filter { ids.contains($0.id) && $0.stage == .printed }.map(\.id)))
    }

    // MARK: Not here yet
    /// People you've photographed who aren't on Papped, with what's waiting for them.
    var absent: [(name: String, shots: [Shot])] {
        data.crew.filter { n in !n.isEmpty && n != Self.nobody && !friends.contains { $0.name == n } }.map { n in
            (n, data.shots.filter { !$0.ofMe && $0.whoID == nil && $0.example != true && $0.who == n }.reversed())
        }
    }
    /// It's somebody who isn't here. The photo waits for them, on this phone.
    func wait(_ id: UUID, for name: String) {
        let n = String(name.trimmed.prefix(24)); guard !n.isEmpty, let i = data.shots.firstIndex(where: { $0.id == id }) else { return }
        data.shots[i].who = n; data.shots[i].whoID = nil; if !data.crew.contains(n) { data.crew.append(n) }
    }
    /// Photos of them from before they were here. Two people can share a name, so they're handed over only when you say it's them.
    func owed(_ f: Friend) -> [Shot] {
        func first(_ s: String) -> String { s.trimmed.lowercased().split(separator: " ").first.map(String.init) ?? "" }
        guard !f.isExample, f.card != nil, !first(f.name).isEmpty else { return [] }
        return absentOrHere(first(f.name), first).filter { data.notThem?.contains("\(f.id)|\($0.who)") != true && $0.date < f.since }
    }
    private func absentOrHere(_ n: String, _ first: (String) -> String) -> [Shot] {
        data.shots.filter {
            !$0.ofMe && $0.whoID == nil && $0.example != true && $0.stage == .printed && $0.who != data.name && first($0.who) == n
        }
    }
    /// The friends something is waiting for.
    var owing: [(friend: Friend, shots: [Shot])] {
        friends.compactMap { f in
            let s = owed(f); return s.isEmpty ? nil : (f, s)
        }
    }
    func handOver(_ s: [Shot], to f: Friend) {
        let ids = Set(s.map(\.id)), was = Set(s.map(\.who)); var d = data
        for i in d.shots.indices where ids.contains(d.shots[i].id) { d.shots[i].whoID = f.id; d.shots[i].who = f.name }
        d.crew.removeAll { was.contains($0) }
        d.mail = (d.mail ?? [:]).merging([f.id: s.map { Letter(kind: .photo, ref: $0.id) }]) { $0 + $1 }; data = d
    }
    func notThem(_ s: [Shot], _ f: Friend) { data.notThem = (data.notThem ?? []) + Set(s.map { "\(f.id)|\($0.who)" }) }

    // MARK: Since you left
    var news: [News] { (data.news ?? []).filter { !isBlocked($0.who) }.sorted { $0.date > $1.date } }
    func tell(_ k: News.Kind, _ f: Friend, on p: UUID? = nil, _ text: String = "") {
        // Five hearts from one person on one photo is one thing that happened.
        let old = (data.news ?? []).filter { !($0.who == f.id && $0.pap == p && $0.kind == k) }
        data.news = Array((old + [News(kind: k, who: f.id, name: f.name, pap: p, text: String(text.prefix(80)))]).suffix(40))
    }
    /// Seen, so it doesn't come back.
    func heard(_ n: [News]) { let ids = Set(n.map(\.id)); data.news?.removeAll { ids.contains($0.id) } }
    /// You've opened the photo, which is the same as having been told.
    func sawPap(_ id: UUID) { if data.news?.contains(where: { $0.pap == id }) == true { data.news?.removeAll { $0.pap == id } } }

    // MARK: Looking back
    /// One photo taken in Papped at least four weeks ago, of you or by you. Each comes up at most once a month.
    func lookBack(now: Date = .now) -> (shot: Shot, friend: Friend?)? {
        let recent = data.back ?? [:], old = now.addingTimeInterval(-28 * 86400)
        let all = data.shots.filter {
            $0.stage == .printed && $0.extra != true && $0.date < old && $0.who != Self.nobody
                && (recent[$0.id.uuidString] ?? .distantPast) < now.addingTimeInterval(-30 * 86400)
        }
        func them(_ s: Shot) -> Friend? {
            s.ofMe ? friends.first { $0.id == s.from } ?? friend(named: s.by) : friends.first { $0.id == s.whoID } ?? friend(named: s.who)
        }
        // Somebody you've removed or blocked is never brought back up.
        let ok = all.filter { s in (s.ofMe ? s.from : s.whoID) == nil || them(s) != nil }
        // Closest to the same day of an earlier week, so Saturday nights come back on Saturdays.
        func off(_ s: Shot) -> Double {
            let d = now.timeIntervalSince(s.date).truncatingRemainder(dividingBy: 7 * 86400); return min(d, 7 * 86400 - d)
        }
        return ok.min { off($0) < off($1) }.map { ($0, them($0)) }
    }
    func lookedBack(_ s: Shot, now: Date = .now) { data.back = (data.back ?? [:]).merging([s.id.uuidString: now]) { $1 } }

    // MARK: The example people going home
    /// The first real friend is here, so nobody made up should be standing next to them. Unless you asked for that.
    func sendCastHome(for name: String) {
        guard hasCast, data.stay != true else { return }; dropExamples(); data.instead = name
    }
}
