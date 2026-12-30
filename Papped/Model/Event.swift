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

    /// Who you're after when it's nobody in particular. Never counts as a person.
    static let night = "The night"
    /// Enough to tell your side of it, not enough to flood it.
    static let limit = 10

    var state: State { let n = Date(); return n < start ? .soon : n < end ? .live : .over }
    var shooters: Int { Set(frames.map(\.by)).count }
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
        let day = 86400.0, supper = night.addingTimeInterval(-day), opening = night.addingTimeInterval(day)
        return [
            Event(
                id: "fred", title: "Fred again..", place: "Mahalaxmi Racecourse, Mumbai", start: night,
                end: night.addingTimeInterval(4.5 * 3600),
                cover: Pic(asset: "red", x: 0.52, y: 0.5), tone: .red,
                frames: [
                    f("fred", night, 4, "walk", "Meera", 0.6, 0.9, "Doors"), f("fred", night, 11, "wind", "Dev", 0.4, 0.6),
                    f("fred", night, 19, "kabir", "Ishaan", 0.5, 0.2),
                    f("fred", night, 52, "aishacam", "Tara", 0.6, 0.45, "Lights go down"),
                    f("fred", night, 58, "riyadark", "Aisha", 0.5, 0.5), f("fred", night, 61, "red", "Zoya", 0.55, 0.5),
                    f("fred", night, 88, "riyaflash", "Kabir", 0.5, 0.3, "The drop"), f("fred", night, 90, "meera", "Dev", 0.5, 0.3),
                    f("fred", night, 91, "aishacam", "Neel", 0.2, 0.5, zoom: 1.7), f("fred", night, 93, "hands", "Meera", 0.46, 0.5),
                    f("fred", night, 126, "wind", "Zoya", 0.45, 0.8, "Everyone needs a cab", zoom: 1.35),
                    f("fred", night, 134, "walk", "Tara", 0.1, 0.7, zoom: 1.5),
                ]),
            Event(
                id: "gallery", title: "Opening night", place: "Kala Ghoda, Mumbai", start: opening,
                end: opening.addingTimeInterval(4 * 3600),
                cover: Pic(asset: "walk", x: 0.5, y: 0.6), tone: .yellow),
            Event(
                id: "supper", title: "Supper for forty", place: "A terrace in Bandra", start: supper,
                end: supper.addingTimeInterval(3 * 3600),
                cover: Pic(asset: "feast", x: 0.5, y: 0.5), tone: .black,
                frames: [
                    f("supper", supper, 6, "flowers", "Aisha", 0.4, 0.5, "Laying the table"),
                    f("supper", supper, 34, "spread", "Neel", 0.3, 0.5),
                    f("supper", supper, 41, "table", "Riya", 0.5, 0.6, "Nobody waited"),
                    f("supper", supper, 47, "bread", "Kabir", 0.2, 0.6),
                    f("supper", supper, 55, "feast", "Meera", 0.5, 0.5),
                    f("supper", supper, 120, "table", "Dev", 0.95, 0.95, "What was left", zoom: 1.5),
                ]),
        ]
    }
}
