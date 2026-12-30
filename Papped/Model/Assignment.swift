import Foundation

/// One brief a week, the same for everyone. A reason to look up, not a streak to protect.
struct Assignment: Hashable {
    let title: String, brief: String
    static let all: [Assignment] = [
        .init(title: "Hands.", brief: "Not the face. You'll still know exactly who it is."),
        .init(title: "Mid-sentence.", brief: "Catch them while they're explaining something they don't fully understand."),
        .init(title: "The person who cooked.", brief: "They're never in the picture. Fix that."),
        .init(title: "Backs.", brief: "Someone you'd recognise from across a street."),
        .init(title: "Waiting.", brief: "For a bus, for chai, for a reply."),
        .init(title: "Shoes by the door.", brief: "A group portrait, without the group."),
        .init(title: "Bad light.", brief: "Tube lights, petrol pumps, the fridge at 2 am."),
        .init(title: "Someone older.", brief: "They'll say they look terrible. They won't."),
        .init(title: "Nobody noticed.", brief: "If they see you, it doesn't count."),
        .init(title: "The good shirt.", brief: "Somebody made an effort this week. Prove it."),
        .init(title: "Asleep.", brief: "Ask them if you can keep it. Ask when they're awake."),
        .init(title: "Leaving.", brief: "The last ten seconds before goodbye."),
    ]
    static func thisWeek(_ d: Date = Date()) -> Assignment {
        let c = Calendar(identifier: .iso8601);
        return all[(c.component(.yearForWeekOfYear, from: d) * 53 + c.component(.weekOfYear, from: d)) % all.count]
    }
    /// Issues come out weekly, on Sundays unless you say otherwise.
    static func toPress(_ day: Int, _ d: Date = Date()) -> String {
        let n = (day - Calendar(identifier: .gregorian).component(.weekday, from: d) + 7) % 7
        return n == 0 ? "today" : n == 1 ? "tomorrow" : "in \(n) days"
    }
}
