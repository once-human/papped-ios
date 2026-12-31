import Foundation

/// A photo as it sits on a page: which one, how it's cropped, what's written under it.
struct Pic: Codable, Hashable {
    var asset: String?
    var file: UUID?
    var caption = ""
    var by = ""
    var x = 0.5
    var y = 0.4
    var zoom = 1.0
    var key: String { file?.uuidString ?? asset ?? "" }
}
enum Tone: String, Codable, CaseIterable { case paper, red, yellow, black }
enum Ink: String, Codable, CaseIterable { case red, yellow, white, black, blue, pink }
enum Layout: String, Codable, CaseIterable { case low, high, centre }

struct Story: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable { case photo, roll, prints, words }
    var id = UUID()
    var kind: Kind
    var title = ""
    var text = ""
    var pics: [Pic] = []
    var tone = Tone.paper
}

struct Article: Codable, Hashable, Identifiable {
    var id = UUID()
    var date = Date()
    /// Empty when it's yours.
    var ownerID = ""
    var owner = ""
    var masthead = "Papped"
    var headline = ""
    var line = ""
    var cover: Pic?
    var ink = Ink.red
    var layout = Layout.low
    var lightText = true
    var stories: [Story] = []
    var pappedBy = 0
    var caught = 0
    var isExample = false
    /// The one of yours it was made from. That one goes when this comes out.
    var replaces: UUID?

    var pics: [Pic] { (cover.map { [$0] } ?? []) + stories.flatMap(\.pics) }
    var shooters: Int { Set(pics.map(\.by).filter { !$0.isEmpty }).count }
    var isBlank: Bool { cover == nil && headline.isEmpty && line.isEmpty && stories.isEmpty }
}

/// A photo of somebody, taken by a friend, that they decided to keep. This is what the feed is made of.
struct Pap: Codable, Hashable, Identifiable {
    var id: UUID
    var who: String
    /// The friend it belongs to. Empty when it's you, or an example.
    var owner = ""
    var by: String
    /// Whoever took it, by id, so their phone knows it's one of theirs.
    var byID: String?
    var date: Date
    var asset: String?
    var file: UUID?
    var on: Bool?
    var x: Double?
    var y: Double?
    /// Set on photos people post themselves, where `by` is empty.
    var more: [UUID]?, text: String?, tags: [Named]?
    /// Every photo in it came straight from the camera in this app.
    var taken: Bool?
    /// Where the locked copies are, while this travels through the server.
    var blobs: [String: Blob]?
    /// They posted it, rather than being caught by a friend.
    var posted: Bool { by.isEmpty }
    var files: [UUID] { (file.map { [$0] } ?? []) + (more ?? []) }
    var pic: Pic { Pic(asset: asset, file: file, caption: posted ? who : "\(who), by \(by)", by: by, x: x ?? 0.5, y: y ?? 0.4) }
    var pics: [Pic] { [pic] + (more ?? []).map { Pic(file: $0, caption: who) } }
    /// "caught by Meera", or "posted by Riya" when it's their own.
    var how: String { posted ? "posted" : "caught by \(by)" }

    /// Six example photos, so the first look isn't an empty page.
    static func examples(_ now: Date) -> [Pap] {
        [
            ("saree", "Aisha", "Meera", 2.0, 0.55, 0.6), ("redcup", "Dev", "Kabir", 9, 0.5, 0.3),
            ("trees", "Kabir", "Aisha", 21, 0.5, 0.75),
            ("seaside", "Dev", "Tara", 30, 0.5, 0.8), ("hills", "Neel", "Meera", 52, 0.85, 0.7), ("shore", "Kabir", "Zoya", 75, 0.55, 0.7),
        ].enumerated().map { i, e in
            Pap(
                id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A\(i)")!, who: e.1, by: e.2,
                date: now.addingTimeInterval(-e.3 * 3600),
                asset: e.0, x: e.4, y: e.5)
        }
    }
}

/// Something waiting to be handed to a friend, phone to phone.
struct Letter: Codable, Hashable, Identifiable {
    enum Kind: String, Codable {
        case photo, pap, issue
        /// No longer sent. Kept so older saves still open.
        case circle
        case edit, ask, answer, nudge, gone, remark, chat, me
        /// "I'm on a new phone. Send me your picture again."
        case wave
        /// A reaction, new words, or taking a message back.
        case touch
        /// No longer sent. Kept so older saves still open.
        case reply
    }
    var id = UUID()
    var kind: Kind
    var ref: UUID
    var text = ""
}

extension Article {
    static let example: Article = {
        func p(_ a: String, _ c: String, _ by: String, _ x: Double, _ y: Double) -> Pic { Pic(asset: a, caption: c, by: by, x: x, y: y) }
        var i = Article(); i.id = UUID(uuidString: "00000000-0000-0000-0000-000000000014")!
        i.date = .distantPast; i.owner = "Example"; i.isExample = true
        i.headline = "Kabir loses\nthe bet."; i.line = "We have\nthe pictures."
        i.cover = p("trees", "Hands up, by Aisha", "Aisha", 0.5, 0.75)
        let ate = [
            p("thali", "Lunch, by Kabir", "Kabir", 0.5, 0.5), p("drinks", "One each, by Meera", "Meera", 0.5, 0.4),
            p("tea", "Working, by Dev", "Dev", 0.5, 0.7), p("pizza", "Gone, by Riya", "Riya", 0.5, 0.6),
            p("noodles", "Roadside, by Aisha", "Aisha", 0.5, 0.65), p("tikki", "Hot, by Kabir", "Kabir", 0.5, 0.5),
            p("seaside", "Breakfast, by Dev", "Dev", 0.5, 0.95), p("petals", "Not food, by Meera", "Meera", 0.5, 0.85),
        ]
        i.stories = [
            Story(
                kind: .photo, text: "Breakfast by the sea. He ate the garnish and asked if there was more.",
                pics: [p("seaside", "Breakfast, by Dev", "Dev", 0.5, 0.8)]),
            Story(kind: .roll, title: "What we ate", pics: ate),
            Story(
                kind: .photo, title: "He kept\nthe cup.",
                text: "Six hours on his feet, no voice by Monday, and one plastic cup that now lives on his desk.",
                pics: [p("redcup", "After the show, by Dev", "Dev", 0.5, 0.3)], tone: .black),
            Story(
                kind: .prints, title: "Caught",
                pics: [
                    p("saree", "Mostly elbow, by Meera", "Meera", 0.55, 0.6), p("hills", "Dev, waiting for rain", "Meera", 0.85, 0.7),
                    p("shore", "Leaving already", "Kabir", 0.55, 0.7),
                ]),
        ]
        return i
    }()
}
