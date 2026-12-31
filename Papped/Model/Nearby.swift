import Foundation
import MultipeerConnectivity

/// What Nearby needs from the app: who you are, who you know, and what's waiting for them.
protocol Desk: AnyObject {
    var identity: Identity { get }
    var myName: String { get }
    /// Whether strangers nearby may read your name. Friends find each other either way.
    var showsName: Bool { get }
    var friendIDs: [String] { get }
    func card(of id: String) -> Data?
    func isBlocked(_ id: String) -> Bool
    func befriend(_ card: Data, _ name: String)
    /// A friend has your chat open.
    func arrived(_ id: String, typing: Bool)
    // Letters, for friends who are here.
    func letters(for id: String) -> [UUID]
    func note(_ letter: UUID, for id: String) -> Note?
    func delivered(_ letter: UUID)
    /// `by` is the friend who carried it, if it didn't come straight from the sender.
    func receive(_ n: Note, from id: String, by: String?) -> Bool
    /// Someone you asked through a link. They're added as soon as their phone is near.
    func isPending(_ id: String) -> Bool
    // Carrying, for friends who aren't.
    var carries: Bool { get }
    /// Friends with something waiting that this carrier hasn't taken yet.
    func wanting(besides carrier: String) -> [String]
    func parcel(to id: String, by carrier: String) -> Parcel?
    func took(_ letter: UUID, carrier: String)
    func carry(_ p: Parcel, from id: String) -> Bool
    func carried(for id: String) -> [Parcel]
    /// No receipt means they couldn't open it, so there's no point carrying it any further.
    func handedOver(_ letter: UUID, receipt: Data?)
    func receipts(for id: String) -> [Receipt]
    func passedOn(_ r: [Receipt])
    /// A carrier brought back proof that something you sent has arrived.
    func confirmed(_ r: [Receipt])
}

struct Receipt: Codable, Hashable { var letter: UUID; var sig: Data }
/// One message between two friends.
struct Note: Codable {
    enum Kind: String, Codable {
        case photo, pap, issue, circle, got, offer, know, carry, full, parcel, receipts
        case edit, ask, answer, nudge, gone, remark, chat, me, wave, touch
        /// "I'm in our chat." Never waits: if they aren't there, it's gone.
        case here
        /// Things people send each other. The rest is phones talking about how to deliver them.
        var isLetter: Bool { ![.here, .got, .offer, .know, .carry, .full, .parcel, .receipts].contains(self) }
    }
    var kind: Kind
    var letter = UUID()
    var jpeg: Data?, date: Date?, pap: Pap?, issue: Article?, photos: [String: Data]?
    var ref: UUID?, text: String?, remark: Remark?, message: Message?, facts: Facts?, to: String?
    var parcel: Parcel?, sig: Data?, blind: [Data]?, receipts: [Receipt]?
}

/// Friends who are near each other, phone to phone, with no server and no internet.
///
/// Phones find each other over Bluetooth and Wi-Fi, prove who they are, then hand over what's waiting: letters for each other,
/// and sealed parcels for friends they both know.
final class Nearby: NSObject, ObservableObject {
    struct Peer: Identifiable, Equatable { let id: String; let name: String; let mc: MCPeerID }
    struct Knock: Identifiable { let id: String; let name: String; let answer: (Bool) -> Void }
    /// One conversation with one phone.
    private final class Link {
        let id: String, mc: MCPeerID, session: MCSession, line: Line, mine: Bool
        var greeted = false, ready = false
        var waiting: UUID?, onGot: ((Note) -> Void)?
        var offered: [String]?, knows: [String] = [], full = false
        init(id: String, mc: MCPeerID, session: MCSession, line: Line, mine: Bool) {
            self.id = id; self.mc = mc; self.session = session; self.line = line; self.mine = mine
        }
    }
    static let biggestNote = 80_000_000

    @Published private(set) var peers: [Peer] = []
    @Published private(set) var here: Set<String> = []
    @Published private(set) var asking: Set<String> = []
    /// People asking to be friends, one at a time.
    @Published private(set) var asks: [Knock] = []
    var ask: Knock? { asks.first }
    weak var desk: Desk?

    private let mine = MCPeerID(displayName: String(UUID().uuidString.prefix(8)))
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var links: [String: Link] = [:]
    private var agreed: Set<String> = []

    // MARK: Finding people
    func start() {
        guard advertiser == nil, let desk else { return }
        let a = MCNearbyServiceAdvertiser(
            peer: mine, discoveryInfo: ["id": desk.identity.id, "name": desk.showsName ? String(desk.myName.prefix(40)) : ""],
            serviceType: "papped")
        let b = MCNearbyServiceBrowser(peer: mine, serviceType: "papped")
        a.delegate = self; b.delegate = self; a.startAdvertisingPeer(); b.startBrowsingForPeers(); advertiser = a; browser = b
    }
    /// Whether your name may be read has changed.
    func rename() {
        guard let old = advertiser, let desk else { return }; old.stopAdvertisingPeer()
        let a = MCNearbyServiceAdvertiser(
            peer: mine, discoveryInfo: ["id": desk.identity.id, "name": desk.showsName ? String(desk.myName.prefix(40)) : ""],
            serviceType: "papped")
        a.delegate = self; a.startAdvertisingPeer(); advertiser = a
    }
    func stop() {
        advertiser?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers(); advertiser = nil; browser = nil
        let old = links.values; links = [:]; old.forEach { $0.session.disconnect() }
        peers = []; here = []; asking = []; agreed = []; asks = [];
    }
    func add(_ p: Peer) { agreed.insert(p.id); asking.insert(p.id); invite(p) }
    func tell(_ id: String, typing: Bool) { if let l = links[id], l.ready { say(l, Note(kind: .here, text: typing ? "typing" : "")) } }
    /// Something new to hand over. Look again at everyone who's here.
    func flush() {
        for l in links.values where l.ready { l.offered = nil; work(l) }
        for p in peers { if desk?.card(of: p.id) != nil { greet(p) } else if desk?.isPending(p.id) == true, links[p.id] == nil { add(p) } }
    }
    /// Friends connect by themselves. The lower id goes first, so two phones don't call each other at the same moment.
    private func greet(_ p: Peer) {
        guard links[p.id] == nil, let me = desk?.identity.id else { return }
        if me < p.id {
            invite(p)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
                guard let self, links[p.id] == nil, peers.contains(p) else { return }
                invite(p)
            }
        }
    }
    private func link(_ id: String, _ mc: MCPeerID, mine first: Bool) -> Link? {
        guard let desk, let line = Line(desk.identity, name: desk.myName) else { return nil }
        let s = MCSession(peer: mine, securityIdentity: nil, encryptionPreference: .required); s.delegate = self
        let l = Link(id: id, mc: mc, session: s, line: line, mine: first); links[id] = l; return l
    }
    private func invite(_ p: Peer) {
        guard links[p.id] == nil, let desk, let l = link(p.id, p.mc, mine: true) else { return }
        browser?.invitePeer(
            p.mc, to: l.session, withContext: try? Wire.encode(["id": desk.identity.id, "name": desk.myName]), timeout: 30)
        // An invitation nobody answers shouldn't block the next one.
        DispatchQueue.main.asyncAfter(deadline: .now() + 34) { [weak self] in if let self, !l.ready { drop(l) } }
    }
    private func drop(_ l: Link) {
        l.session.disconnect()
        guard links[l.id] === l else { return }
        links[l.id] = nil; here.remove(l.id); asking.remove(l.id)
        guard l.ready, let p = peers.first(where: { $0.id == l.id }), desk?.card(of: l.id) != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if let self, peers.contains(p) { greet(p) } }
    }

    // MARK: Talking
    private func raw(_ l: Link, _ tag: UInt8, _ d: Data) { try? l.session.send(Data([tag]) + d, toPeers: [l.mc], with: .reliable) }
    private func say(_ l: Link, _ n: Note) { if let d = try? Wire.encode(n), let s = l.line.seal(d) { raw(l, 2, s) } }
    private func hello(_ l: Link) { if !l.greeted { l.greeted = true; raw(l, 0, l.line.hello) } }
    /// Sends one thing and waits to hear it arrived before sending the next.
    private func hand(_ l: Link, _ n: Note, then: @escaping (Note) -> Void) { l.waiting = n.letter; l.onGot = then; say(l, n) }

    private func work(_ l: Link) {
        guard l.ready, let desk else { return }
        if l.waiting == nil {
            if let r = Optional(desk.receipts(for: l.id)), !r.isEmpty {
                hand(l, Note(kind: .receipts, receipts: r)) { _ in desk.passedOn(r) }
            } else if let id = desk.letters(for: l.id).first {
                if var n = desk.note(id, for: l.id) {
                    n.letter = id;
                    hand(l, n) { got in
                        // Their phone has no room. Stop here, and try again next time.
                        if got.kind == .full { l.waiting = UUID() } else { desk.delivered(id) }
                    }
                } else {
                    desk.delivered(id); DispatchQueue.main.async { self.work(l) }
                }
            } else if let p = desk.carried(for: l.id).first {
                hand(l, Note(kind: .parcel, letter: p.letter, parcel: p)) { got in
                    if got.kind == .full { l.waiting = UUID() } else { desk.handedOver(p.letter, receipt: got.sig) }
                }
            } else if l.offered == nil {
                // "I have something for these people. Do you know any of them?"
                let w = desk.wanting(besides: l.id); l.offered = w; l.knows = []; l.full = false
                if !w.isEmpty { hand(l, Note(kind: .offer, blind: w.map(l.line.blind))) { _ in } }
            } else if !l.full, let p = l.knows.lazy.compactMap({ desk.parcel(to: $0, by: l.id) }).first {
                hand(l, Note(kind: .carry, letter: p.letter, parcel: p)) { got in
                    if got.kind == .full { l.full = true } else { desk.took(p.letter, carrier: l.id) }
                }
            }
        }
    }
    private func heard(_ n: Note, _ l: Link) {
        guard let desk, desk.card(of: l.id) != nil, !desk.isBlocked(l.id) else { return }
        func ok(_ sig: Data? = nil) { say(l, Note(kind: .got, letter: n.letter, sig: sig)) }
        switch n.kind {
        case let k where k.isLetter: if desk.receive(n, from: l.id, by: nil) { ok() } else { say(l, Note(kind: .full, letter: n.letter)) }
        case .got, .full, .know:
            guard l.waiting == n.letter, let f = l.onGot else { return }
            if n.kind == .know { l.knows = (l.offered ?? []).filter { (n.blind ?? []).contains(l.line.blind($0)) } }
            l.waiting = nil; l.onGot = nil; f(n); work(l)
        case .here: desk.arrived(l.id, typing: n.text == "typing")
        case .offer:
            let known = desk.carries ? (n.blind ?? []).prefix(300).filter { b in desk.friendIDs.contains { l.line.blind($0) == b } } : []
            say(l, Note(kind: .know, letter: n.letter, blind: Array(known)))
        case .carry:
            guard let p = n.parcel, p.letter == n.letter, p.to != l.id, desk.card(of: p.to) != nil, desk.carry(p, from: l.id) else {
                say(l, Note(kind: .full, letter: n.letter)); return
            }
            ok(); for o in links.values where o.id == p.to { work(o) }
        case .parcel:
            if let p = n.parcel, p.letter == n.letter, p.to == desk.identity.id {
                if let (from, d) = desk.identity.unwrap(p, card: desk.card), !desk.isBlocked(from), var m = try? Wire.decode(Note.self, d),
                    m.kind.isLetter
                {
                    m.letter = p.letter
                    if desk.receive(m, from: from, by: l.id) {
                        ok(desk.identity.receipt(p.letter))
                    } else {
                        say(l, Note(kind: .full, letter: n.letter))
                    }
                } else {
                    ok()
                }
            }
        case .receipts: desk.confirmed(n.receipts ?? []); ok()
        default: break
        }
    }

}

extension Nearby: MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate, MCSessionDelegate {
    func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo i: [String: String]?) {
        guard let id = i?["id"], let name = i?["name"], id.count == 32 else { return }
        DispatchQueue.main.async { [self] in
            guard let desk, browser === b, id != desk.identity.id, !desk.isBlocked(id) else { return }
            // Someone who restarted the app comes back with a new address.
            if let l = links[id], l.mc != p { drop(l) }
            let new = Peer(id: id, name: String(name.prefix(40)), mc: p)
            peers.removeAll { $0.id == id }; peers.append(new);
            if desk.card(of: id) != nil { greet(new) } else if desk.isPending(id) { add(new) }
        }
    }
    func browser(_ b: MCNearbyServiceBrowser, lostPeer p: MCPeerID) { DispatchQueue.main.async { self.peers.removeAll { $0.mc == p } } }
    func advertiser(
        _ a: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer p: MCPeerID, withContext c: Data?,
        invitationHandler h: @escaping (Bool, MCSession?) -> Void
    ) {
        guard let c, c.count < 2048, let n = try? Wire.decode([String: String].self, c), let id = n["id"], id.count == 32 else {
            h(false, nil); return
        }
        DispatchQueue.main.async { [self] in
            guard let desk, !desk.isBlocked(id), id != desk.identity.id else { h(false, nil); return }
            let accept = { [self] in
                if let old = links[id] {
                    // We both called at once: the lower id's call wins.
                    if old.mine, !old.ready, desk.identity.id < id { h(false, nil); return }
                    old.session.disconnect(); links[id] = nil
                }
                h(true, link(id, p, mine: false)?.session)
            }
            if desk.card(of: id) != nil || agreed.contains(id) { accept(); return }
            guard !asks.contains(where: { $0.id == id }), asks.count < 10 else { h(false, nil); return }
            asks.append(
                Knock(id: id, name: String((n["name"] ?? "Someone").prefix(40))) { yes in
                    self.asks.removeAll { $0.id == id }
                    if yes { self.agreed.insert(id); accept() } else { h(false, nil) }
                })
        }
    }
    private func link(_ s: MCSession) -> Link? { links.values.first { $0.session === s } }
    func session(_ s: MCSession, peer p: MCPeerID, didChange st: MCSessionState) {
        DispatchQueue.main.async { [self] in
            guard let l = link(s) else { return }
            if st == .connected { hello(l) } else if st == .notConnected { drop(l) }
        }
    }
    func session(_ s: MCSession, didReceive d: Data, fromPeer p: MCPeerID) {
        guard let tag = d.first, d.count <= Self.biggestNote else { return }
        let d = Data(d.dropFirst())
        DispatchQueue.main.async { [self] in
            guard let l = link(s), let desk else { return }
            switch tag {
            case 0:
                guard desk.card(of: l.id) != nil || agreed.contains(l.id), let proof = l.line.meet(d, expecting: l.id) else {
                    drop(l); return
                }
                hello(l); raw(l, 1, proof)
            case 1:
                guard l.line.prove(d), let h = l.line.them else { drop(l); return }
                if desk.card(of: l.id) == nil { desk.befriend(h.card, String(h.name.prefix(40))) }
                agreed.remove(l.id); asking.remove(l.id); l.ready = true; here.insert(l.id); work(l)
            default:
                // A message that doesn't open means somebody changed it. Hang up.
                guard let o = l.line.unseal(d) else { drop(l); return }
                if let n = try? Wire.decode(Note.self, o) { heard(n, l) }
            }
        }
    }
    func session(_ s: MCSession, didReceive stream: InputStream, withName n: String, fromPeer p: MCPeerID) { stream.close() }
    func session(_ s: MCSession, didStartReceivingResourceWithName n: String, fromPeer p: MCPeerID, with progress: Progress) {
        progress.cancel()
    }
    func session(_ s: MCSession, didFinishReceivingResourceWithName n: String, fromPeer p: MCPeerID, at u: URL?, withError e: Error?) {}
}
