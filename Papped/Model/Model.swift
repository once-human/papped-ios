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
        i.headline = "No photos,\nplease."; i.line = "Four tries,\none elbow."
        i.cover = p("saree", "Aisha, mostly elbow", "Meera", 0.55, 0.6)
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
                    p("trees", "Hands up, by Aisha", "Aisha", 0.5, 0.75), p("hills", "Dev, waiting for rain", "Meera", 0.85, 0.7),
                    p("shore", "Leaving already", "Kabir", 0.55, 0.7),
                ]),
        ]
        return i
    }()
}
