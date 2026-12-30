import CryptoKit
import Foundation

/// Why something didn't work, in words that can go on screen.
enum Trouble: Error, Equatable {
    case offline, refused(Int, String)
    var words: String {
        switch self {
        case .offline: "No connection. Try again in a moment.";
        case .refused(_, let s): s
        }
    }
    static func words(_ e: Error) -> String { (e as? Trouble)?.words ?? Trouble.offline.words }
}

/// Signed requests to the Papped server. Every one is proved with your key, so there's no password or login to steal.
final class Server {
    static let address = Bundle.main.object(forInfoDictionaryKey: "PappedServer") as? String ?? ""
    let base: URL
    private let web: URLSession
    /// How far this phone's clock is from the server's, in milliseconds.
    private var skew = 0.0, last = 0

    init(_ base: URL) {
        self.base = base; let c = URLSessionConfiguration.ephemeral
        c.waitsForConnectivity = false; c.httpMaximumConnectionsPerHost = 6; c.urlCache = nil; c.httpCookieStorage = nil;
        web = URLSession(configuration: c)
    }
    convenience init?() { guard !Self.address.isEmpty, let u = URL(string: Self.address) else { return nil }; self.init(u) }

    static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    @discardableResult func call(
        _ method: String, _ path: String, _ body: Data? = nil, as me: Identity? = nil, headers: [String: String] = [:], timeout: Double = 60
    ) async throws -> Data {
        for go in 0..<2 {
            guard let u = URL(string: path, relativeTo: base) else { throw Trouble.offline }
            var r = URLRequest(url: u, timeoutInterval: timeout); r.httpMethod = method; r.httpBody = body
            headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
            if let me {
                // Always later than the one before, so the server can tell which of two changes is newer.
                let t = max(last + 1, Int(Date().timeIntervalSince1970 * 1000 + skew)); last = t
                let said = "papped-req-1|\(method)|\(path)|\(t)|\(Self.hex(Data(SHA256.hash(data: body ?? Data()))))"
                r.setValue(me.card.base64EncodedString(), forHTTPHeaderField: "x-card"); r.setValue("\(t)", forHTTPHeaderField: "x-time")
                r.setValue(try me.signing.signature(for: Data(said.utf8)).base64EncodedString(), forHTTPHeaderField: "x-sig")
            }
            let d: Data, h: HTTPURLResponse
            do {
                let (a, b) = try await web.data(for: r); guard let b = b as? HTTPURLResponse else { throw Trouble.offline }
                d = a; h = b
            } catch is CancellationError { throw CancellationError() } catch {
                if Task.isCancelled { throw CancellationError() }; throw Trouble.offline
            }
            if h.statusCode == 425, go == 0, let n = h.value(forHTTPHeaderField: "x-now").flatMap(Double.init) {
                skew = n - Date().timeIntervalSince1970 * 1000; last = 0; continue
            }
            guard h.statusCode == 200 else {
                let e = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["error"] as? String
                throw Trouble.refused(h.statusCode, e ?? "Something went wrong. Try again.")
            }
            return d
        }
        throw Trouble.refused(425, "Check the date and time on this iPhone.")
    }
    func json<T: Decodable>(
        _ t: T.Type, _ method: String, _ path: String, _ body: [String: Any]? = nil, as me: Identity? = nil, timeout: Double = 60
    )
        async throws -> T
    {
        let d = try await call(method, path, try body.map { try JSONSerialization.data(withJSONObject: $0) }, as: me, timeout: timeout)
        guard let v = try? JSONDecoder().decode(t, from: d) else { throw Trouble.refused(500, "Papped needs an update.") }; return v
    }
}
