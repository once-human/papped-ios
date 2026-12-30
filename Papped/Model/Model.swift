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
struct Reply: Codable, Hashable, Identifiable { var id = UUID(); var from: String; var text: String }
struct Ad: Codable, Hashable, Identifiable { var id = UUID(); var text: String; var replies: [Reply] = [] }

struct Issue: Codable, Hashable, Identifiable {
    var id = UUID()
    var number = 0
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
    var ads: [Ad] = []
    var pappedBy = 0
    var caught = 0
    var isExample = false

    var pics: [Pic] { (cover.map { [$0] } ?? []) + stories.flatMap(\.pics) }
    var shooters: Int { Set(pics.map(\.by).filter { !$0.isEmpty }).count }
    var isBlank: Bool { cover == nil && headline.isEmpty && line.isEmpty && stories.isEmpty }
}

/// Something waiting to be handed to a friend, phone to phone.
struct Letter: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case photo, issue, reply }
    var id = UUID()
    var kind: Kind
    var ref: UUID
    var text = ""
}

extension Issue {
    static let example: Issue = {
        func p(_ a: String, _ c: String, _ by: String, _ x: Double, _ y: Double) -> Pic { Pic(asset: a, caption: c, by: by, x: x, y: y) }
        var i = Issue(); i.id = UUID(uuidString: "00000000-0000-0000-0000-000000000014")!
        i.number = 14; i.date = .distantPast; i.owner = "Example"; i.isExample = true
        i.headline = "Nobody did\nthe dishes."; i.line = "Kabir loses the bet.\nWe have the pictures.";
        i.cover = p("flowers", "Dinner", "Meera", 0.38, 0.5)
        let dinner = [
            p("table", "Dinner, by Riya", "Riya", 0.5, 0.6), p("flowers", "Dinner, by Meera", "Meera", 0.4, 0.85),
            p("bread", "Dinner, by Aisha", "Aisha", 0.15, 0.6), p("feast", "Dinner, by Kabir", "Kabir", 0.6, 0.48),
            p("spread", "Dinner, by Meera", "Meera", 0.2, 0.5), p("table", "Dinner, by Riya", "Riya", 0.95, 0.95),
            p("bread", "Dinner, by Aisha", "Aisha", 0.85, 0.6), p("spread", "Dinner, by Kabir", "Kabir", 0.8, 0.5),
            p("feast", "Dinner, by Kabir", "Kabir", 0.5, 0.9),
        ]
        i.stories = [
            Story(kind: .photo, text: "Four phones, one table, and a chicken that Riya still won't talk about.", pics: [dinner[0]]),
            Story(kind: .roll, title: "Saturday dinner", pics: dinner),
            Story(
                kind: .photo, title: "Kabir loses the bet.",
                text: "He said he could go a whole weekend without checking his phone. He made it to lunch.",
                pics: [p("kabir", "Kabir, by Meera", "Meera", 0.5, 0.25)], tone: .black),
            Story(
                kind: .prints, title: "Caught",
                pics: [
                    p("meera", "Meera, by Kabir", "Kabir", 0.5, 0.35), p("walk", "Dev, late", "Aisha", 0.6, 0.8),
                    p("hands", "Aisha says no", "Dev", 0.46, 0.5),
                ]),
        ]
        return i
    }()
}
