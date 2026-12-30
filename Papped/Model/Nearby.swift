import Foundation
import MultipeerConnectivity

/// Friends meet phone to phone. No server: if you're not close enough to be caught, you're not close enough to connect.
final class Nearby: NSObject, ObservableObject {
    struct Peer: Identifiable, Equatable { let id: String; let name: String; let mc: MCPeerID }
    struct Ask: Identifiable { let id: String; let name: String; let answer: (Bool) -> Void }
    struct Note: Codable {
        enum Kind: String, Codable { case hello, photo, issue, reply, got }; var kind: Kind; var id = ""; var name = ""; var letter = "";
        var jpeg: Data?; var issue: Issue?; var photos: [String: Data]?; var ad: UUID?; var text: String?
    }

    @Published var peers: [Peer] = []
    @Published var ask: Ask?
    @Published var asking: Set<String> = []

    var me: () -> (id: String, name: String) = { ("", "") }
    var isFriend: (String) -> Bool = { _ in false }
    var isBlocked: (String) -> Bool = { _ in false }
    var befriend: (String, String) -> Void = { _, _ in }
    var received: (Note, String) -> Void = { _, _ in }
    var outbox: (String) -> [String] = { _ in [] }
    var write: (String, String) -> Note? = { _, _ in nil }
    var delivered: (String) -> Void = { _ in }

    private let mine = MCPeerID(displayName: String(UUID().uuidString.prefix(8)))
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var sessions: [MCPeerID: MCSession] = [:]
    private var ids: [MCPeerID: String] = [:]
    private var agreed: Set<String> = []
    private var ready: Set<String> = []
    private var sending: Set<String> = []

    func start() {
        guard advertiser == nil else { return }
        let m = me()
        let a = MCNearbyServiceAdvertiser(
            peer: mine, discoveryInfo: ["id": m.id, "name": String(m.name.prefix(40))], serviceType: "papped")
        let b = MCNearbyServiceBrowser(peer: mine, serviceType: "papped")
        a.delegate = self; b.delegate = self; a.startAdvertisingPeer(); b.startBrowsingForPeers(); advertiser = a; browser = b
    }
    func stop() {
        advertiser?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers(); advertiser = nil; browser = nil
        sessions.values.forEach { $0.disconnect() }; sessions = [:]; ready = []; sending = []; peers = []; asking = []
    }
    func add(_ p: Peer) { agreed.insert(p.id); asking.insert(p.id); connect(p) }
    /// Hand over anything waiting for friends who are here now.
    func flush() { for p in peers where isFriend(p.id) && !outbox(p.id).isEmpty { ready.contains(p.id) ? deliver(p.id) : connect(p) } }

    private func session(_ p: MCPeerID) -> MCSession {
        if let s = sessions[p] { return s }
        let s = MCSession(peer: mine, securityIdentity: nil, encryptionPreference: .required); s.delegate = self; sessions[p] = s; return s
    }
    private func connect(_ p: Peer) {
        guard sessions[p.mc] == nil else { return }
        let m = me(), hello = try? JSONEncoder().encode(Note(kind: .hello, id: m.id, name: m.name))
        browser?.invitePeer(p.mc, to: session(p.mc), withContext: hello, timeout: 30)
    }
    private func send(_ n: Note, to p: MCPeerID) {
        if let d = try? JSONEncoder().encode(n) { try? sessions[p]?.send(d, toPeers: [p], with: .reliable) }
    }
    private func deliver(_ id: String) {
        guard let p = ids.first(where: { $0.value == id && sessions[$0.key] != nil })?.key else { return }
        for l in outbox(id) where !sending.contains(l) {
            if let n = write(id, l) { sending.insert(l); send(n, to: p) } else { delivered(l) }
        }
    }
    private func drop(_ p: MCPeerID) { sessions[p] = nil; if let id = ids[p] { ready.remove(id); asking.remove(id) }; sending = [] }
}

extension Nearby: MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate, MCSessionDelegate {
    func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo i: [String: String]?) {
        guard let id = i?["id"], let name = i?["name"], !id.isEmpty else { return }
        DispatchQueue.main.async { [self] in
            guard id != me().id, !isBlocked(id) else { return }
            ids[p] = id; peers.removeAll { $0.id == id }; peers.append(Peer(id: id, name: name, mc: p)); flush()
        }
    }
    func browser(_ b: MCNearbyServiceBrowser, lostPeer p: MCPeerID) { DispatchQueue.main.async { self.peers.removeAll { $0.mc == p } } }
    func advertiser(
        _ a: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer p: MCPeerID, withContext c: Data?,
        invitationHandler h: @escaping (Bool, MCSession?) -> Void
    ) {
        guard let c, c.count < 4096, let n = try? JSONDecoder().decode(Note.self, from: c), !n.id.isEmpty else { h(false, nil); return }
        DispatchQueue.main.async { [self] in
            guard !isBlocked(n.id) else { h(false, nil); return }
            ids[p] = n.id
            let accept = {
                self.sessions[p] = nil; h(true, self.session(p))
            }
            if isFriend(n.id) || agreed.contains(n.id) { accept(); return }
            guard ask == nil else { h(false, nil); return }
            ask = Ask(id: n.id, name: String(n.name.prefix(40))) { yes in
                self.ask = nil; if yes { self.agreed.insert(n.id); accept() } else { h(false, nil) }
            }
        }
    }
    func session(_ s: MCSession, peer p: MCPeerID, didChange st: MCSessionState) {
        DispatchQueue.main.async { [self] in
            guard sessions[p] === s else { return }
            if st == .connected {
                let m = me(); send(Note(kind: .hello, id: m.id, name: m.name), to: p)
            } else if st == .notConnected {
                drop(p)
            }
        }
    }
    func session(_ s: MCSession, didReceive d: Data, fromPeer p: MCPeerID) {
        guard d.count < 30_000_000, let n = try? JSONDecoder().decode(Note.self, from: d) else { return }
        DispatchQueue.main.async { [self] in
            guard sessions[p] === s, let id = ids[p] else { return }
            switch n.kind {
            case .hello:
                guard n.id == id, isFriend(id) || agreed.contains(id) else { s.disconnect(); return }
                if !isFriend(id) { befriend(id, String(n.name.prefix(40))) }
                agreed.remove(id); asking.remove(id); ready.insert(id); deliver(id)
            case .photo, .issue, .reply:
                guard isFriend(id), !isBlocked(id) else { return }
                received(n, id); send(Note(kind: .got, letter: n.letter), to: p)
            case .got: if sending.remove(n.letter) != nil { delivered(n.letter) }
            }
        }
    }
    func session(_ s: MCSession, didReceive stream: InputStream, withName n: String, fromPeer p: MCPeerID) { stream.close() }
    func session(_ s: MCSession, didStartReceivingResourceWithName n: String, fromPeer p: MCPeerID, with progress: Progress) {
        progress.cancel()
    }
    func session(_ s: MCSession, didFinishReceivingResourceWithName n: String, fromPeer p: MCPeerID, at u: URL?, withError e: Error?) {}
}
