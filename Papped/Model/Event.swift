import Foundation

/// Something happening in one place for a few hours. Anyone can look. Only people who were there can add to it.
///
/// Every event here is an example. With a server, events arrive from there and the place is checked when a photo is taken.
struct Event: Identifiable, Hashable {
    enum State { case live, soon, over }
    let id: String
    let title: String
    let place: String
    let start: Date
    let end: Date
    let cover: Pic
    let tone: Tone
    var frames: [Frame] = []
    /// How many people the server says were shooting, before their photos have arrived.
    var counted = 0
    /// Real events have an id from the server. Examples have a word.
    var isReal: Bool { UUID(uuidString: id) != nil }

    /// Who you're after when it's nobody in particular. Never counts as a person.
    static let night = "The night"
    /// Enough to tell your side of it, not enough to flood it.
    static let limit = 10

    var state: State { let n = Date(); return n < start ? .soon : n < end ? .live : .over }
    var shooters: Int { max(counted, Set(frames.map(\.by)).count) }
}

/// One photo on an event's timeline.
struct Frame: Identifiable, Hashable {
    let id: String
    let pic: Pic
    let at: Date
    let by: String
    /// A heading that starts here, such as "Doors".
    var chapter: String?
    /// Set when it's yours.
    var shot: UUID?
}

/// One of your photos, added to an event.
struct Post: Codable, Hashable { var shot: UUID; var event: String }

extension Event {
    /// Three example events around a night that started at `night`.
    static func examples(night: Date) -> [Event] {
        func f(
            _ e: String, _ start: Date, _ m: Double, _ a: String, _ by: String, _ x: Double, _ y: Double, _ chapter: String? = nil,
            zoom: Double = 1
        ) -> Frame {
            Frame(
                id: "\(e)-\(Int(m))", pic: Pic(asset: a, caption: "", by: by, x: x, y: y, zoom: zoom), at: start.addingTimeInterval(m * 60),
                by: by, chapter: chapter)
        }
        let day = 86400.0, supper = night.addingTimeInterval(-day * 0.58), opening = night.addingTimeInterval(day * 0.86)
        return [
            Event(
                id: "fred", title: "Fred again..", place: "India tour, December", start: night, end: night.addingTimeInterval(4.5 * 3600),
                cover: Pic(asset: "redhands", x: 0.45, y: 0.5), tone: .red,
                frames: [
                    f("fred", night, 4, "gate", "Meera", 0.5, 0.45, "Doors"), f("fred", night, 26, "cup", "Dev", 0.5, 0.45),
                    f("fred", night, 38, "redcup", "Ishaan", 0.5, 0.3), f("fred", night, 58, "flare", "Tara", 0.45, 0.9, "Lights go down"),
                    f("fred", night, 64, "keys", "Aisha", 0.5, 1), f("fred", night, 71, "blue", "Zoya", 0.5, 0.6),
                    f("fred", night, 92, "redhands", "Kabir", 0.5, 0.5, "The drop"), f("fred", night, 93, "stage", "Dev", 0.5, 0.5),
                    f("fred", night, 118, "crowd", "Neel", 0.5, 0.6),
                    f("fred", night, 131, "letters", "Zoya", 0.4, 0.5, "Everyone needs a cab"),
                    f("fred", night, 138, "street", "Tara", 0.5, 0.12, zoom: 1.45),
                ]),
            Event(
                id: "gallery", title: "Last light", place: "The beach, bring a jumper", start: opening,
                end: opening.addingTimeInterval(2 * 3600),
                cover: Pic(asset: "sand", x: 0.56, y: 0.5), tone: .yellow),
            Event(
                id: "supper", title: "Flower market", place: "Before breakfast", start: supper, end: supper.addingTimeInterval(3 * 3600),
                cover: Pic(asset: "market", x: 0.5, y: 0.5), tone: .black,
                frames: [
                    f("supper", supper, 6, "market", "Aisha", 0.5, 0.75, "Under the yellow roof"),
                    f("supper", supper, 22, "petals", "Neel", 0.5, 0.85), f("supper", supper, 31, "petals", "Kabir", 0.5, 0.15, zoom: 1.4),
                    f("supper", supper, 74, "tea", "Dev", 0.5, 0.6, "Then tea"),
                ]),
        ]
    }
}
