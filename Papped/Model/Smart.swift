import Foundation

/// What your phone works out about the people around you. All of it is worked out here, from what's already here. None of it is ever sent,
/// and nobody can see it, not even as a number.
extension Store {
    /// How close you are to somebody: what you say to each other, react to, answer and photograph. Older things count for less: half after two weeks.
    func closeness(now: Date = .now) -> [String: Double] {
        var out: [String: Double] = [:]; let me = identity.id
        func add(_ id: String, _ n: Double, _ at: Date) {
            guard id != me, !id.isEmpty else { return };
            out[id, default: 0] += n * pow(0.5, max(0, now.timeIntervalSince(at)) / (14 * 86400))
        }
        for (id, c) in data.chats ?? [:] {
            // Talking both ways counts. Ten messages from somebody you never answer don't.
            var mine = 0.0, theirs = 0.0
            for m in c.suffix(200) {
                let w = pow(0.5, max(0, now.timeIntervalSince(m.date)) / (14 * 86400)); if m.mine { mine += w } else { theirs += w }
            }
            out[id, default: 0] += 2 * (mine * theirs).squareRoot() + 0.3 * mine
        }
        let owner = Dictionary((data.paps ?? []).map { ($0.id, $0.owner) }) { a, _ in a }, own = Set((data.own ?? []).map(\.id))
        for r in data.remarks ?? [] {
            if r.byID == me, let o = owner[r.pap] {
                add(o, r.text.isEmoji ? 1 : 2, r.date)
            } else if own.contains(r.pap) {
                add(r.byID, r.text.isEmoji ? 0.6 : 1.4, r.date)
            }
        }
        for p in (data.own ?? []) + (data.paps ?? []) {
            let who = (p.tags ?? []).filter(\.ok).map(\.id);
            if p.owner.isEmpty { who.forEach { add($0, 4, p.date) } } else if who.contains(me) { add(p.owner, 4, p.date) }
        }
        let ids = Dictionary(friends.map { ($0.name, $0.id) }) { a, _ in a }
        for s in data.shots where s.example != true { if let i = ids[s.ofMe ? s.by : s.who] { add(i, 3, s.date) } }
        return out.filter { isFriend($0.key) }
    }
    /// Friends, the closest first.
    var closest: [Friend] {
        let c = closeness();
        return friends.sorted {
            let a = c[$0.id] ?? 0, b = c[$1.id] ?? 0; return a == b ? $0.name < $1.name : a > b
        }
    }
    /// Who's probably in it, given who you've already named: friends who keep turning up in the same photos as them.
    func likely(with: [Friend]) -> [Friend] {
        let c = closeness(), top = max(1, c.values.max() ?? 1), have = Set(with.map(\.id)); var near: [String: Double] = [:]
        for p in (data.own ?? []) + (data.paps ?? []) {
            var who = Set((p.tags ?? []).filter(\.ok).map(\.id)); if !p.owner.isEmpty { who.insert(p.owner) }
            let both = who.intersection(have).count;
            if both > 0 { for w in who where !have.contains(w) { near[w, default: 0] += Double(both) } }
        }
        return friends.sorted {
            let a = (near[$0.id] ?? 0) * 0.6 + (c[$0.id] ?? 0) / top, b = (near[$1.id] ?? 0) * 0.6 + (c[$1.id] ?? 0) / top
            return a == b ? $0.name < $1.name : a > b
        }
    }
    /// The feed, in the order it happened, except that somebody you're close to can move up by as much as three hours. Nothing is left out and
    /// nothing is put in.
    var ranked: [Pap] {
        let all = feed; if let byCloseness { return byCloseness }
        let c = closeness(), top = max(1, c.values.max() ?? 1)
        let out = all.map { ($0, $0.date.addingTimeInterval((c[$0.owner] ?? 0) / top * 3 * 3600)) }.sorted { $0.1 > $1.1 }.map(\.0)
        byCloseness = out; return out
    }

    /// Somebody you aren't friends with, who your friends are.
    struct Known: Identifiable { let id: String, name: String, through: [Friend] }
    /// People who turn up in your friends' photos and comments. The more of your friends know them, the higher they are.
    var known: [Known] {
        var via: [String: Set<String>] = [:], names: [String: String] = [:]
        func saw(_ id: String, _ n: String, _ by: String) {
            guard id != identity.id, !id.isEmpty, !isFriend(id), !isBlocked(id), isFriend(by) else { return };
            via[id, default: []].insert(by); names[id] = n
        }
        let owner = Dictionary((data.paps ?? []).map { ($0.id, $0.owner) }) { a, _ in a }
        for r in data.remarks ?? [] { if let o = owner[r.pap] { saw(r.byID, r.by, o) } }
        for p in data.paps ?? [] { for t in p.tags ?? [] where t.ok { saw(t.id, t.name, p.owner) } }
        let c = closeness()
        return via.map { id, by in
            Known(
                id: id, name: names[id] ?? "", through: friends.filter { by.contains($0.id) }.sorted { (c[$0.id] ?? 0) > (c[$1.id] ?? 0) })
        }
        .sorted {
            ($0.through.count, $0.through.map { c[$0.id] ?? 0 }.reduce(0, +)) > (
                $1.through.count, $1.through.map { c[$0.id] ?? 0 }.reduce(0, +)
            )
        }
    }
    /// Every photo with both of you in it, or one of you taken by the other. Newest first.
    func together(_ f: Friend) -> [Pap] {
        let me = identity.id
        return feed.filter { p in
            let who = Set((p.tags ?? []).filter(\.ok).map(\.id))
            return isMine(p)
                ? who.contains(f.id) || p.by == f.name
                : p.owner == f.id ? who.contains(me) || p.by == data.name : who.contains(f.id) && who.contains(me)
        }
    }

    // MARK: Looking for things
    /// Finds photos by who's in them, what was said, when it was, and what's in the picture. Every word has to fit somewhere.
    func search(_ t: String, labels: [String: [String]]) -> [Pap] {
        let words = t.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter {
            !["the", "a", "in", "at", "of", "with", "and", "from"].contains($0)
        }
        guard !words.isEmpty else { return [] }
        return feed.compactMap { p -> (Pap, Double)? in
            let who = ([p.who, p.by] + (p.tags ?? []).filter(\.ok).map(\.name)).joined(separator: " ").lowercased(),
                said = (p.text ?? "").lowercased()
            let talk = remarks(on: p).map(\.text).joined(separator: " ").lowercased(),
                when = (p.date.formatted(.dateTime.weekday(.wide).month(.wide).year()) + " " + p.date.spoken).lowercased()
            let sees = (labels[p.key] ?? []).joined(separator: " "); var n = 0.0
            for w in words {
                func has(_ s: String) -> Bool {
                    s.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains {
                        $0.hasPrefix(w) || w.count > 4 && w.hasPrefix($0) && $0.count > 3
                    }
                }
                let s = has(who) ? 4 : has(said) ? 3 : has(sees) ? 2 : has(when) ? 1.5 : has(talk) ? 1 : 0.0; if s == 0 { return nil };
                n += s
            }
            return (p, n)
        }.sorted { $0.1 == $1.1 ? $0.0.date > $1.0.date : $0.1 > $1.1 }.map(\.0)
    }
}
extension Pap { var key: String { file?.uuidString ?? asset ?? "" } }

/// Choosing the good ones out of a lot of photos of the same few hours.
enum Judge {
    struct Look { var id: String; var date: Date; var good: Double; var print: [Swift.Float]; var faces = 0; var useful = false }
    /// Splits photos into outings: a gap of four hours starts a new one. Newest first.
    static func outings(_ d: [(id: String, date: Date)], gap: TimeInterval = 4 * 3600) -> [[(id: String, date: Date)]] {
        var out: [[(id: String, date: Date)]] = []
        for x in d.sorted(by: { $0.date < $1.date }) {
            if let l = out.last?.last, x.date.timeIntervalSince(l.date) < gap { out[out.count - 1].append(x) } else { out.append([x]) }
        }
        return out.reversed()
    }
    /// Takes the best, then the best that isn't like anything taken so far, and so on. Receipts and screenshots never get in.
    static func best(_ all: [Look], most: Int) -> [Look] {
        var left = all.filter { !$0.useful }, out: [Look] = []
        func alike(_ a: Look, _ b: Look) -> Double {
            guard a.print.count == b.print.count, !a.print.isEmpty else { return 0 }; var d = 0.0
            for i in a.print.indices { let x = Double(a.print[i] - b.print[i]); d += x * x }
            // Shots of the same moment are close in time as well.
            return max(0, 1 - d.squareRoot() / 0.9) + (abs(a.date.timeIntervalSince(b.date)) < 20 ? 0.25 : 0)
        }
        while out.count < most, !left.isEmpty {
            let s = left.map { l in l.good - 1.3 * (out.map { alike(l, $0) }.max() ?? 0) }, i = s.indices.max { s[$0] < s[$1] }!
            // Better to show five good ones than eight with three nobody wants.
            if !out.isEmpty, s[i] < -0.35 { break }
            out.append(left.remove(at: i))
        }
        return out.sorted { $0.date < $1.date }
    }
}

/// A night several of you were at, put together from everybody's photos.
struct Evening: Identifiable, Equatable {
    /// The day it started on. One in the morning still belongs to the night before.
    let id: Date
    /// In the order they happened.
    var paps: [Pap]
    /// Everybody in them and everybody who took them. You aren't in this list, but you may have been there.
    var people: [String], mine: Bool
    /// "Last night", "Saturday", "12 December".
    func title(now: Date = .now) -> String {
        let c = Calendar.current, days = c.dateComponents([.day], from: id, to: Evening.start(now)).day ?? 0
        return days <= 0
            ? "Tonight"
            : days == 1 && c.component(.hour, from: now) < 18
                ? "Last night" : days < 7 ? id.formatted(.dateTime.weekday(.wide)) : id.formatted(.dateTime.day().month(.wide))
    }
    /// Six in the evening to five in the morning. Nothing for a photo taken in the day.
    static func night(_ d: Date) -> Date? {
        let h = Calendar.current.component(.hour, from: d); return h >= 18 || h < 5 ? start(d) : nil
    }
    static func start(_ d: Date) -> Date { Calendar.current.startOfDay(for: d.addingTimeInterval(-5 * 3600)) }
}
extension Store {
    /// The last few nights with at least three photos from at least two of you.
    func evenings(now: Date = .now) -> [Evening] {
        var by: [Date: [Pap]] = [:]
        for p in feed where p.asset == nil && now.timeIntervalSince(p.date) < 45 * 86400 {
            if let n = Evening.night(p.date) { by[n, default: []].append(p) }
        }
        return by.compactMap { d, all in
            guard all.reduce(0, { $0 + max(1, $1.files.count) }) >= 3 else { return nil }
            let people = all.flatMap { p in [p.who, p.by] + (p.tags ?? []).filter(\.ok).map(\.name) }.filter { !$0.isEmpty }
            let set = Set(people); guard set.count >= 2 else { return nil }
            // Whoever's in the most of it first.
            let often = Dictionary(people.map { ($0, 1) }, uniquingKeysWith: +)
            let names = set.subtracting([data.name, "You"]).sorted { often[$0]! == often[$1]! ? $0 < $1 : often[$0]! > often[$1]! }
            return Evening(id: d, paps: all.sorted { $0.date < $1.date }, people: names, mine: names.count < set.count)
        }.sorted { $0.id > $1.id }.prefix(5).map { $0 }
    }
}
