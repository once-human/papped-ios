import SwiftUI

struct Friend: Codable, Identifiable, Equatable { var id: String; var name: String; var since = Date() }

struct Shot: Codable, Identifiable, Equatable {
    enum Stage: String, Codable { case roll, sheet, printed }
    var id = UUID()
    var who: String
    var by: String
    var date = Date()
    var stage: Stage = .roll
    var ofMe = false
    var file: String { id.uuidString + ".jpg" }
}

/// Anything that can be shown as a print: a bundled sample or one of your own shots.
struct Print: Identifiable, Equatable {
    var id: String
    var asset: String?
    var shot: Shot?
    var caption: String
    var back: String
    var by: String
    var focus: UnitPoint = .center
}

@Observable final class Store {
    struct Saved: Codable {
        var name = "", crew: [String] = [], shots: [Shot] = [], joined = false
        var vote: String?, circled: Set<String> = [], ads: [String] = [], replies: [String: String] = [:]
        // Added later, so optional: older saves still open.
        var me: String?, friends: [Friend]?, outbox: [String: [UUID]]?, lookouts: [String]?
    }
    var data = Saved() { didSet { save() } }
    static let perDay = 12
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()
    @ObservationIgnored private let dir: URL = {
        guard Camera.isTest else { return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
        let t = FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: t, withIntermediateDirectories: true); return t
    }()
    @ObservationIgnored private var loaded = false

    init() {
        if let d = try? Data(contentsOf: dir.appending(path: "papped.json")), let s = try? JSONDecoder().decode(Saved.self, from: d) { data = s }
        if data.me == nil { data.me = UUID().uuidString }
        loaded = true; save()
    }
    private func save() {
        guard loaded, let d = try? JSONEncoder().encode(data) else { return }
        try? d.write(to: dir.appending(path: "papped.json"), options: .atomic)
    }

    var roll: [Shot] { data.shots.filter { $0.stage == .roll && !$0.ofMe } }
    var sheet: [Shot] { data.shots.filter { $0.stage != .roll && !$0.ofMe } }
    var printed: [Shot] { data.shots.filter { $0.stage == .printed && !$0.ofMe }.reversed() }
    var waiting: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .roll } }
    var friends: [Friend] { data.friends ?? [] }
    var lookouts: [String] { data.lookouts ?? [] }
    /// Everyone you might point a camera at.
    var names: [String] { data.crew + friends.map(\.name).filter { !data.crew.contains($0) } }
    func isFriend(_ id: String) -> Bool { friends.contains { $0.id == id } }
    func befriend(_ id: String, _ name: String) { if !isFriend(id) { data.friends = friends + [Friend(id: id, name: name)] } }
    func unfriend(_ f: Friend) { data.friends = friends.filter { $0.id != f.id }; data.outbox?[f.id] = nil }
    func look(_ n: String, _ on: Bool) { data.lookouts = lookouts.filter { $0 != n } + (on ? [n] : []) }
    func person(_ f: Friend) -> Person {
        let p = data.shots.filter { !$0.ofMe && $0.who == f.name && $0.stage == .printed }.reversed().map(print)
        return Person(id: f.id, name: f.name, pappedBy: p.isEmpty ? 0 : 1, caught: ofMe.contains { $0.by == f.name } ? 1 : 0, line: p.isEmpty ? "Not caught yet." : "Caught, by you.", photos: p)
    }
    func waitingFor(_ id: String) -> [Shot] { let q = data.outbox?[id] ?? []; return data.shots.filter { q.contains($0.id) } }
    /// Printed photos of a friend wait here until your phones are next to each other.
    func queue(_ ids: Set<UUID>) {
        var box = data.outbox ?? [:]
        for f in friends { let s = data.shots.filter { ids.contains($0.id) && $0.who == f.name && !$0.ofMe }.map(\.id); if !s.isEmpty { box[f.id, default: []] += s } }
        data.outbox = box
    }
    func jpegs(_ id: String) -> [(String, Data)] { waitingFor(id).compactMap { s in (try? Data(contentsOf: dir.appending(path: s.file))).map { (s.id.uuidString, $0) } } }
    func delivered(_ photo: String) { guard let u = UUID(uuidString: photo) else { return }; data.outbox = data.outbox?.mapValues { $0.filter { $0 != u } } }
    func receive(_ jpeg: Data, from id: String) {
        guard waiting.count < 60, let f = friends.first(where: { $0.id == id }), let i = UIImage(data: jpeg), i.size.width <= 4000, i.size.height <= 4000 else { return }
        _ = add(i, who: data.name, by: f.name, ofMe: true)
    }
    var ofMe: [Shot] { data.shots.filter { $0.ofMe && $0.stage == .printed }.reversed() }
    /// The only number that matters: how many different people have caught you, in person.
    var pappedBy: Int { Set(ofMe.map(\.by)).count }
    var caught: Int { Set(sheet.map(\.who)).count }
    func times(_ name: String) -> Int { sheet.filter { $0.who == name }.count }
    var left: Int { max(0, Self.perDay - data.shots.filter { !$0.ofMe && Calendar.current.isDateInToday($0.date) }.count) }

    func image(_ s: Shot) -> UIImage? {
        if let i = cache.object(forKey: s.file as NSString) { return i }
        guard let i = UIImage(contentsOfFile: dir.appending(path: s.file).path) else { return nil }
        cache.setObject(i, forKey: s.file as NSString); return i
    }
    func add(_ image: UIImage, who: String, by: String, ofMe: Bool) -> Shot? {
        let s = Shot(who: who, by: by, ofMe: ofMe)
        guard let d = image.jpegData(compressionQuality: 0.88), (try? d.write(to: dir.appending(path: s.file), options: .atomic)) != nil else { return nil }
        cache.setObject(image, forKey: s.file as NSString)
        data.shots.append(s); return s
    }
    func set(_ ids: Set<UUID>, _ stage: Shot.Stage) {
        var d = data; for i in d.shots.indices where ids.contains(d.shots[i].id) { d.shots[i].stage = stage }; data = d
    }
    func remove(_ s: Shot) {
        data.shots.removeAll { $0.id == s.id }
        if data.vote == s.id.uuidString { data.vote = nil }
        try? FileManager.default.removeItem(at: dir.appending(path: s.file))
    }
    func startOver() { data.shots.forEach { try? FileManager.default.removeItem(at: dir.appending(path: $0.file)) }; data = Saved(me: data.me) }

    func print(_ s: Shot) -> Print {
        Print(id: s.id.uuidString, shot: s, caption: s.ofMe ? "\(s.who), by \(s.by)" : s.who, back: "\(s.who),\n\(s.date.formatted(.dateTime.weekday(.wide).hour().minute()))", by: s.by)
    }
}

enum Sample {
    static let caught = [
        Print(id: "meera", asset: "meera", caption: "Meera, by Kabir", back: "Did not see me\nuntil the flash.", by: "Kabir", focus: .init(x: 0.5, y: 0.35)),
        Print(id: "walk", asset: "walk", caption: "Dev, late", back: "Late, as always.", by: "Aisha", focus: .init(x: 0.6, y: 0.8)),
        Print(id: "kabir", asset: "kabir", caption: "Kabir lost the bet", back: "Pay up.", by: "Meera", focus: .init(x: 0.5, y: 0.25))]
    static let covers = [caught[0], caught[2], Print(id: "hands", asset: "hands", caption: "Aisha", back: "", by: "Dev", focus: .init(x: 0.46, y: 0.5))]
    static let dinner: [Print] = {
        let d: [(String, String, CGFloat, CGFloat)] = [("table", "Riya", 0.5, 0.6), ("flowers", "Meera", 0.4, 0.85), ("bread", "Aisha", 0.15, 0.6), ("feast", "Kabir", 0.6, 0.48), ("spread", "Meera", 0.2, 0.5), ("table", "Riya", 0.95, 0.95), ("bread", "Aisha", 0.85, 0.6), ("spread", "Kabir", 0.8, 0.5), ("feast", "Kabir", 0.5, 0.9)]
        return d.enumerated().map { i, p in Print(id: "dinner\(i)", asset: p.0, caption: "Dinner, by \(p.1)", back: "Nobody did\nthe dishes.", by: p.1, focus: .init(x: p.2, y: p.3)) }
    }()
}
