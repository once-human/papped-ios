import CoreLocation
import Foundation
import Security

/// Talks to the Papped server: who you are, letters to friends who aren't here, and live events.
///
/// Everything still works without it. Friends next to you hand things over phone to phone, as before.
@MainActor @Observable final class Server {
    struct Trouble: LocalizedError { var errorDescription: String?; var status = 0 }
    struct Me: Decodable { var token: String; var id: String; var name: String; var known: Bool }

    /// Read from server.txt, which isn't in git. No file, no server.
    static let home: URL? = Bundle.main.url(forResource: "server", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap { URL(string: $0.trimmed) }

    private(set) var signedIn = Keychain.token != nil
    private(set) var reachable = false
    /// The last thing that went wrong with something you asked for.
    var trouble: String?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var rehearsing = false
    @ObservationIgnored private let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    // MARK: Asking
    @discardableResult
    func ask(_ method: String, _ path: String, body: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        guard let home = Self.home else { throw Trouble(errorDescription: "This build has no server.") }
        var r = URLRequest(url: home.appending(path: path)); r.httpMethod = method; r.httpBody = body
        if let t = Keychain.token { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        let (d, a): (Data, URLResponse)
        do { (d, a) = try await net.data(for: r) } catch {
            reachable = false; throw Trouble(errorDescription: "Can't reach Papped right now.")
        }
        reachable = true
        let status = (a as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            struct No: Decodable { var error: String }
            if status == 401, Keychain.token != nil, !path.contains("auth") { Keychain.token = nil; signedIn = false }
            throw Trouble(errorDescription: (try? JSONDecoder().decode(No.self, from: d))?.error ?? "Something went wrong.", status: status)
        }
        return d
    }
    private func json(_ v: [String: String]) -> Data? { try? JSONEncoder().encode(v) }

    // MARK: You
    /// Sends a code. In test mode the server hands it back instead, so it can be shown.
    func start(_ phone: String) async throws -> String? {
        struct Sent: Decodable { var code: String? }
        return try JSONDecoder().decode(Sent.self, from: await ask("POST", "v1/auth/start", body: json(["phone": phone]))).code
    }
    func verify(_ phone: String, _ code: String) async throws -> Me {
        let me = try JSONDecoder().decode(Me.self, from: await ask("POST", "v1/auth/verify", body: json(["phone": phone, "code": code])))
        Keychain.token = me.token; signedIn = true; return me
    }
    func rename(_ n: String) async { if signedIn { _ = try? await ask("PUT", "v1/me", body: json(["name": String(n.prefix(24))])) } }
    func signOut() async { _ = try? await ask("DELETE", "v1/session"); Keychain.token = nil; signedIn = false }
    /// Deletes the account on the server too. Throws if it couldn't, so nobody is told it's gone when it isn't.
    func leave() async throws { if signedIn { try await ask("DELETE", "v1/me"); Keychain.token = nil; signedIn = false } }

    // MARK: Friends
    func invite() async throws -> String {
        struct Code: Decodable { var code: String }
        return try JSONDecoder().decode(Code.self, from: await ask("POST", "v1/friends/invite")).code
    }
    struct Known: Decodable { var id, name: String }
    func join(_ code: String) async throws -> Known {
        try JSONDecoder().decode(Known.self, from: await ask("POST", "v1/friends/join", body: json(["code": code])))
    }
    func quietly(_ method: String, _ path: String) { if signedIn { Task { _ = try? await ask(method, path) } } }

    // MARK: Post
    /// Sends what's waiting, collects what has arrived, and looks at what's on.
    func sync(_ store: Store) async {
        guard signedIn, !busy, !Camera.isTest || rehearsing else { return }
        busy = true; defer { busy = false }
        guard let known = try? JSONDecoder().decode([Known].self, from: await ask("GET", "v1/friends")) else { return }
        for f in known where !store.isFriend(f.id) { store.befriend(f.id, f.name) }
        // Someone you added in person becomes a friend here too, once you've both signed in.
        for f in store.friends where !known.contains(where: { $0.id == f.id }) { _ = try? await ask("PUT", "v1/friends/\(f.id)") }
        for f in known {
            for l in store.waitingFor(f.id) {
                guard let n = store.note(for: l), let d = try? JSONEncoder().encode(n) else { store.delivered(l.id.uuidString); continue }
                do { try await ask("PUT", "v1/letters/\(l.id.uuidString)/to/\(f.id)", body: d); store.delivered(l.id.uuidString) } catch {
                    break
                }
            }
        }
        struct Waiting: Decodable { var id: String; var from: String }
        for w in (try? JSONDecoder().decode([Waiting].self, from: await ask("GET", "v1/letters"))) ?? [] {
            if !(store.data.collected ?? []).contains(w.id) {
                guard let d = try? await ask("GET", "v1/letters/\(w.id)") else { continue }
                if let n = try? JSONDecoder().decode(Nearby.Note.self, from: d) { store.receive(n, from: w.from) }
                store.data.collected = Array(((store.data.collected ?? []) + [w.id]).suffix(300))
            }
            _ = try? await ask("DELETE", "v1/letters/\(w.id)")
        }
        await events(store)
    }

    // MARK: Events
    private struct Night: Decodable {
        var id, title, place: String; var starts, ends: Double; var shooters: Int; var cover: String?
    }
    private struct Shown: Decodable { var id: String; var taken: Double; var state, by: String; var mine: Bool }

    func events(_ store: Store) async {
        guard let l = try? JSONDecoder().decode([Night].self, from: await ask("GET", "v1/events")) else { return }
        var out: [Event] = []
        for (i, n) in l.enumerated() {
            let cover = n.cover.flatMap(UUID.init); if let cover { await fetch(cover, store) }
            var e = Event(
                id: n.id, title: n.title, place: n.place, start: Date(timeIntervalSince1970: n.starts / 1000),
                end: Date(timeIntervalSince1970: n.ends / 1000), cover: Pic(file: cover), tone: [.red, .yellow, .black][i % 3])
            e.frames = store.live.first { $0.id == n.id }?.frames ?? []; e.counted = n.shooters; out.append(e)
        }
        if out != store.live { store.live = out }
    }
    /// One night's photos. Fetched when somebody opens it.
    func open(_ event: String, _ store: Store) async {
        guard signedIn, UUID(uuidString: event) != nil,
            let l = try? JSONDecoder().decode([Shown].self, from: await ask("GET", "v1/events/\(event)"))
        else { return }
        var frames: [Frame] = []
        for s in l {
            guard let id = UUID(uuidString: s.id) else { continue }
            if s.mine, store.isPosted(id, at: event) { continue }
            await fetch(id, store)
            frames.append(Frame(id: s.id, pic: Pic(file: id, by: s.by), at: Date(timeIntervalSince1970: s.taken / 1000), by: s.by))
            if let i = store.live.firstIndex(where: { $0.id == event }) { store.live[i].frames = frames }
        }
        if let i = store.live.firstIndex(where: { $0.id == event }) { store.live[i].frames = frames }
    }
    private func fetch(_ id: UUID, _ store: Store) async {
        if store.image(id) == nil, let d = try? await ask("GET", "v1/photos/\(id.uuidString)") { store.keep(d, id) }
    }
    /// Adds your photo to a real event. The server checks where and when it was taken.
    func post(_ s: Shot, to event: String, _ store: Store) async {
        guard UUID(uuidString: event) != nil else { return }
        do {
            guard signedIn else { throw Trouble(errorDescription: "Sign in from Settings to add photos to an event.") }
            guard let lat = s.lat, let lon = s.lon else {
                throw Trouble(errorDescription: "Papped didn't know where that was taken. Allow location for Papped, then take another.")
            }
            guard let d = store.image(s.id)?.jpegData(compressionQuality: 0.8) else {
                throw Trouble(errorDescription: "That photo is missing.")
            }
            try await ask(
                "PUT", "v1/events/\(event)/photos/\(s.id.uuidString)", body: d,
                headers: ["X-Taken": String(Int(s.date.timeIntervalSince1970 * 1000)), "X-Lat": String(lat), "X-Lon": String(lon)])
        } catch { store.unpost(s.id, from: event); trouble = error.localizedDescription }
    }
    func report(_ about: String, _ reason: String) {
        guard signedIn, let b = json(["about": about, "reason": reason]) else { return }
        Task { _ = try? await ask("POST", "v1/reports", body: b) }
    }
}

/// The sign-in token, kept where other apps and backups can't read it.
enum Keychain {
    private static let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "papped", kSecAttrAccount: "token"]
    static var token: String? {
        get {
            var o: CFTypeRef?
            guard SecItemCopyMatching(q.merging([kSecReturnData: true]) { $1 } as CFDictionary, &o) == errSecSuccess else { return nil }
            return (o as? Data).flatMap { String(data: $0, encoding: .utf8) }
        }
        set {
            SecItemDelete(q as CFDictionary)
            guard let d = newValue?.data(using: .utf8) else { return }
            SecItemAdd(
                q.merging([kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary,
                nil)
        }
    }
}

/// Where you are, asked for only while the camera is open at a real event.
final class Whereabouts: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private(set) var here: CLLocationCoordinate2D?
    override init() { super.init(); m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyNearestTenMeters }
    func start() { m.requestWhenInUseAuthorization(); m.startUpdatingLocation() }
    func stop() { m.stopUpdatingLocation(); here = nil }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        if let p = l.last, p.horizontalAccuracy >= 0, p.horizontalAccuracy < 500, -p.timestamp.timeIntervalSinceNow < 120 {
            here = p.coordinate
        }
    }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}
}

#if DEBUG
    import UIKit
    extension Server {
        /// Signs in, makes a friend, trades photos and posts to an event against a running server, then deletes the account.
        func rehearse(_ store: Store, code: String, event: String) async {
            var out: [String] = []; func note(_ s: String) { out.append(s) }
            rehearsing = true; UIApplication.shared.isIdleTimerDisabled = true
            do {
                store.setNight(); store.data.name = "Riya"; store.data.joined = true
                let phone = "+9198111\(Int.random(in: 10000...99999))", c = try await start(phone) ?? ""
                do { _ = try await verify(phone, c == "000000" ? "111111" : "000000"); note("FAIL wrong code let in") } catch {
                    note("ok wrong code: \(error.localizedDescription)")
                }
                let me = try await verify(phone, c); store.data.me = me.id; await rename("Riya"); note("ok signed in")
                let f = try await join(code); store.befriend(f.id, f.name); note("ok friend \(f.name)")
                let p = store.add(UIImage(named: "ridges")!, who: f.name, by: "Riya", ofMe: false)!; store.set([p.id], .printed);
                store.queue([p.id])
                while busy { try await Task.sleep(for: .milliseconds(100)) }
                await sync(store)
                note("\(store.waitingFor(f.id).isEmpty ? "ok" : "FAIL") sent, \(store.waitingFor(f.id).count) left")
                note("\(store.waiting.count == 1 ? "ok" : "FAIL") received \(store.waiting.count)"); await sync(store)
                note("\(store.waiting.count == 1 ? "ok" : "FAIL") not twice")
                note("\(store.event(event) != nil ? "ok" : "FAIL") event is on Home: \(store.events.first?.title ?? "")")
                let s = store.add(UIImage(named: "ridges")!, who: Event.night, by: "Riya", ofMe: false, event: event)!;
                store.set([s.id], .printed)
                store.post(s.id, to: event); try await Task.sleep(for: .seconds(1))
                note("\(!store.isPosted(s.id, at: event) && trouble != nil ? "ok" : "FAIL") no location, no post: \(trouble ?? "")");
                trouble = nil
                store.locate(s.id, 28.6, 77.2); store.post(s.id, to: event); try await Task.sleep(for: .seconds(1.5))
                note("\(!store.isPosted(s.id, at: event) ? "ok" : "FAIL") wrong city: \(trouble ?? "")"); trouble = nil
                store.locate(s.id, 19.0001, 72.8); store.post(s.id, to: event); try await Task.sleep(for: .seconds(1.5))
                note("\(store.isPosted(s.id, at: event) && trouble == nil ? "ok" : "FAIL") was there, posted")
                await open(event, store); note("\(store.event(event)?.frames.count == 2 ? "ok" : "FAIL") both photos on the night")
                try await leave(); note("\(!signedIn ? "ok" : "FAIL") account deleted")
            } catch { note("FAIL \(error.localizedDescription)") }
            try? out.joined(separator: "\n").write(
                to: URL.documentsDirectory.appending(path: "rehearsal.txt"), atomically: true, encoding: .utf8)
            rehearsing = false
        }
    }
#endif
