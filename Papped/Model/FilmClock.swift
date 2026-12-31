import Foundation

/// When to count, when to take a frame, and when to give up. It knows nothing about cameras, so it can be tested.
struct FilmClock {
    enum Say: Equatable { case count(Int), grab, wait, lost }
    let most: Int
    private let starts: Double
    private var next: Double, last: Double, seen = 0, got = 0
    init(_ t: Double, most: Int) { self.most = most; starts = t + 3; next = t + 3; last = t }
    /// Any face will do. The phone gives the same person a new number whenever it loses them for a moment.
    mutating func see(_ t: Double, face: Bool) -> Say {
        if face { last = t }
        // You're allowed to look away while it counts. Only leaving stops it.
        if t < starts { return t - last > 1.8 ? .lost : .count(Int((starts - t).rounded(.up))) }
        return t >= next ? .grab : .wait
    }
    mutating func took(_ t: Double, face: Bool) { next = max(next + 1 / 20, t - 0.02); got += 1; if face { seen += 1 } }
    /// Nothing until it has all its frames. Then whether there was a face in enough of them; hiding for most of it is fine.
    var worked: Bool? { got < most ? nil : seen * 4 >= most }
}
