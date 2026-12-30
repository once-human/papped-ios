import CryptoKit
import Foundation
import Security

/// Who you are: two secret keys that never leave this phone.
///
/// Your id is made from the public halves, so nobody can use your id without also having your keys.
struct Identity {
    let signing: Curve25519.Signing.PrivateKey
    let opening: Curve25519.KeyAgreement.PrivateKey

    init() { signing = .init(); opening = .init() }
    private init?(saved d: Data) {
        guard d.count == 64, let s = try? Curve25519.Signing.PrivateKey(rawRepresentation: d.prefix(32)),
            let o = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: d.suffix(32))
        else { return nil }
        signing = s; opening = o
    }
    /// The public halves. This is what a friend keeps to know you by.
    var card: Data { signing.publicKey.rawRepresentation + opening.publicKey.rawRepresentation }
    var id: String { Self.id(of: card) }

    static func id(of card: Data) -> String { SHA256.hash(data: card).prefix(16).map { String(format: "%02x", $0) }.joined() }
    static func signer(_ card: Data) -> Curve25519.Signing.PublicKey? {
        card.count == 64 ? try? .init(rawRepresentation: card.prefix(32)) : nil
    }
    static func opener(_ card: Data) -> Curve25519.KeyAgreement.PublicKey? {
        card.count == 64 ? try? .init(rawRepresentation: card.suffix(32)) : nil
    }
    /// Six digits two people can read to each other, to be sure they're adding the phone in front of them.
    static func code(_ a: String, _ b: String) -> String {
        let n = SHA256.hash(data: Data([a, b].sorted().joined(separator: "|").utf8)).prefix(4).reduce(0) { $0 << 8 | Int($1) } % 1_000_000
        return String(format: "%03d %03d", n / 1000, n % 1000)
    }

    // MARK: Keychain
    private static let place: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "papped.identity", kSecAttrAccount: "me",
    ]
    /// The saved keys, or new ones the first time. They aren't backed up or synced, so a copy of the backup can't pretend to be you.
    static func load() -> Identity {
        var out: CFTypeRef?
        let s = SecItemCopyMatching(place.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out)
        if s == errSecSuccess, let i = (out as? Data).flatMap(Identity.init(saved:)) { return i }
        let new = Identity()
        if s == errSecSuccess { SecItemDelete(place as CFDictionary) }
        if s == errSecSuccess || s == errSecItemNotFound {
            SecItemAdd(
                place.merging([
                    kSecValueData: new.signing.rawRepresentation + new.opening.rawRepresentation,
                    kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                ]) { $1 } as CFDictionary, nil)
        }
        return new
    }
    static func forget() { SecItemDelete(place as CFDictionary) }

    // MARK: Parcels
    /// Seals something so only the owner of `card` can open it. Whoever carries it sees who it's for, and nothing else.
    func wrap(_ payload: Data, letter: UUID, to card: Data) -> Parcel? {
        guard let their = Self.opener(card) else { return nil }
        let to = Self.id(of: card), once = Curve25519.KeyAgreement.PrivateKey(), eph = once.publicKey.rawRepresentation
        guard let shared = try? once.sharedSecretFromKeyAgreement(with: their),
            let sig = try? signing.signature(for: Parcel.signed(letter, to, eph, payload)),
            let inside = try? Wire.encode(Parcel.Inside(from: id, sig: sig, payload: payload)),
            let box = try? ChaChaPoly.seal(inside, using: Parcel.key(shared, eph, letter, to), authenticating: Parcel.label(letter, to))
        else { return nil }
        return Parcel(letter: letter, to: to, eph: eph, box: box.combined)
    }
    /// Opens a parcel, and only believes it if the friend it claims to be from signed it.
    func unwrap(_ p: Parcel, card: (String) -> Data?) -> (from: String, payload: Data)? {
        guard p.to == id, let e = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: p.eph),
            let shared = try? opening.sharedSecretFromKeyAgreement(with: e), let b = try? ChaChaPoly.SealedBox(combined: p.box),
            let d = try? ChaChaPoly.open(b, using: Parcel.key(shared, p.eph, p.letter, p.to), authenticating: Parcel.label(p.letter, p.to)),
            let i = try? Wire.decode(Parcel.Inside.self, d), let c = card(i.from),
            Self.signer(c)?.isValidSignature(i.sig, for: Parcel.signed(p.letter, p.to, p.eph, i.payload)) == true
        else { return nil }
        return (i.from, i.payload)
    }
    /// "I got it", signed, so a carrier can't claim to have delivered something they didn't.
    func receipt(_ letter: UUID) -> Data? { try? signing.signature(for: Data("papped-got-1|\(letter.uuidString)|\(id)".utf8)) }
    static func isReceipt(_ sig: Data, for letter: UUID, by card: Data) -> Bool {
        signer(card)?.isValidSignature(sig, for: Data("papped-got-1|\(letter.uuidString)|\(id(of: card))".utf8)) == true
    }
}

/// Something sealed for one person, carried by another.
struct Parcel: Codable, Hashable {
    var letter: UUID
    var to: String
    var eph: Data
    var box: Data
    struct Inside: Codable { var from: String, sig: Data, payload: Data }

    static func label(_ l: UUID, _ to: String) -> Data { Data("papped-parcel-1|\(l.uuidString)|\(to)".utf8) }
    static func signed(_ l: UUID, _ to: String, _ eph: Data, _ payload: Data) -> Data {
        label(l, to) + eph + Data(SHA256.hash(data: payload))
    }
    static func key(_ s: SharedSecret, _ eph: Data, _ l: UUID, _ to: String) -> SymmetricKey {
        s.hkdfDerivedSymmetricKey(using: SHA256.self, salt: eph, sharedInfo: label(l, to), outputByteCount: 32)
    }
}

/// Binary property lists, so photos travel as they are and don't grow.
enum Wire {
    static func encode(_ v: some Encodable) throws -> Data {
        let e = PropertyListEncoder(); e.outputFormat = .binary; return try e.encode(v)
    }
    static func decode<T: Decodable>(_ t: T.Type, _ d: Data) throws -> T { try PropertyListDecoder().decode(t, from: d) }
}

/// A private line between two phones that have proved who they are.
///
/// Each side sends a hello with its card and a one-time key, then signs both hellos. Someone in the middle can't sign,
/// so they can't join in, and the one-time keys mean old conversations stay closed even if a phone is stolen later.
final class Line {
    struct Hello: Codable { var card: Data, name: String, once: Data }
    private let me: Identity
    private let once = Curve25519.KeyAgreement.PrivateKey()
    let hello: Data
    private(set) var them: Hello?
    private(set) var open = false
    private var transcript = Data()
    private var out: SymmetricKey?, into: SymmetricKey?, files: SymmetricKey?
    private var sent: UInt64 = 0, got: UInt64 = 0

    init?(_ me: Identity, name: String) {
        self.me = me
        guard let h = try? Wire.encode(Hello(card: me.card, name: name, once: once.publicKey.rawRepresentation)) else { return nil }
        hello = h
    }
    /// Takes their hello and gives back our proof. Fails if the card isn't the one that belongs to `id`.
    func meet(_ d: Data, expecting id: String) -> Data? {
        guard them == nil, d.count < 4096, let h = try? Wire.decode(Hello.self, d), Identity.id(of: h.card) == id, id != me.id,
            let k = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: h.once),
            let shared = try? once.sharedSecretFromKeyAgreement(with: k)
        else { return nil }
        let first = me.id < id, a = Data(SHA256.hash(data: hello)), b = Data(SHA256.hash(data: d))
        transcript = Data("papped-line-1".utf8) + (first ? a + b : b + a)
        func key(_ what: String) -> SymmetricKey {
            shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: transcript, sharedInfo: Data(what.utf8), outputByteCount: 32)
        }
        out = key(first ? "low to high" : "high to low"); into = key(first ? "high to low" : "low to high"); files = key("files")
        them = h; return try? me.signing.signature(for: transcript + Data(me.id.utf8))
    }
    func prove(_ sig: Data) -> Bool {
        guard let c = them?.card, Identity.signer(c)?.isValidSignature(sig, for: transcript + Data(Identity.id(of: c).utf8)) == true
        else { return false }
        open = true; return true
    }
    private func nonce(_ n: UInt64) -> ChaChaPoly.Nonce {
        try! ChaChaPoly.Nonce(data: Data(count: 4) + withUnsafeBytes(of: n.littleEndian) { Data($0) })
    }
    /// Every message is numbered, so one can't be repeated, dropped or swapped without the line closing.
    func seal(_ d: Data) -> Data? {
        guard open, let out, let b = try? ChaChaPoly.seal(d, using: out, nonce: nonce(sent)) else { return nil }
        sent += 1; return b.ciphertext + b.tag
    }
    func unseal(_ d: Data) -> Data? {
        guard open, let into, d.count >= 16,
            let b = try? ChaChaPoly.SealedBox(nonce: nonce(got), ciphertext: d.dropLast(16), tag: d.suffix(16)),
            let p = try? ChaChaPoly.open(b, using: into)
        else { return nil }
        got += 1; return p
    }
    func sealFile(_ d: Data, _ name: String) -> Data? {
        files.flatMap { try? ChaChaPoly.seal(d, using: $0, authenticating: Data(name.utf8)).combined }
    }
    func openFile(_ d: Data, _ name: String) -> Data? {
        files.flatMap { k in
            (try? ChaChaPoly.SealedBox(combined: d)).flatMap { try? ChaChaPoly.open($0, using: k, authenticating: Data(name.utf8)) }
        }
    }
    /// Lets two friends find out who they both know without naming anybody else.
    func blind(_ id: String) -> Data { Data(SHA256.hash(data: transcript + Data(id.utf8))) }
}
