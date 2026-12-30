#if DEBUG
    import SwiftUI

    /// The widget at its real sizes, on something like a Home Screen.
    struct WidgetPreview: View {
        @Environment(Store.self) private var store
        var body: some View {
            let i = store.tray.first, p = store.feed.first { $0.id == i?.id }, u = p?.asset.flatMap { UIImage(named: $0) }
            func box(_ s: WidgetCard.Size, _ w: CGFloat, _ h: CGFloat, empty: Bool = false) -> some View {
                WidgetCard(item: empty ? nil : i, image: u, size: s).frame(width: w, height: h).background(WidgetPaper()).clipShape(
                    RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            return VStack(spacing: 18) {
                HStack(spacing: 18) {
                    box(.small, 158, 158); box(.small, 158, 158, empty: true)
                }
                box(.wide, 338, 158); box(.large, 338, 354)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.gray)
        }
    }

    /// Three people and one photo, with the app's own data code and no radio. Run it with `-rehearse`.
    @MainActor enum Rehearsal {
        static func run() -> String {
            var out: [String] = [], bad = 0
            func check(_ s: String, _ ok: Bool) { out.append((ok ? "ok    " : "FAIL  ") + s); if !ok { bad += 1 } }
            func person(_ n: String) -> Store { let s = Store(); s.data.name = n; s.data.joined = true; return s }
            func meet(_ a: Store, _ b: Store) { a.befriend(b.identity.card, b.data.name); b.befriend(a.identity.card, a.data.name) }
            func hand(_ a: Store, _ b: Store) {
                for l in a.letters(for: b.identity.id) {
                    if var n = a.note(l, for: b.identity.id) { n.letter = l; b.receive(n, from: a.identity.id, by: nil) }
                    a.delivered(l)
                }
            }
            let riya = person("Riya"), aisha = person("Aisha"), kabir = person("Kabir")
            let R = riya.identity.id, A = aisha.identity.id, K = kabir.identity.id
            meet(riya, aisha); meet(riya, kabir); meet(aisha, kabir)
            // New friends swap profiles first.
            for a in [riya, aisha, kabir] { for b in [riya, aisha, kabir] where a !== b { hand(a, b) } }
            check("everyone has two friends", [riya, aisha, kabir].allSatisfy { $0.friends.count == 2 })
            guard let u = UIImage(named: "redcup"), let s = riya.add(u, who: "Kabir", by: "Riya", ofMe: false) else {
                return "FAIL no photo"
            }
            riya.set([s.id], .printed); riya.queue([s.id])
            check("one letter waiting for Kabir, none for Aisha", riya.letters(for: K).count == 1 && riya.letters(for: A).isEmpty)

            // Riya only sees Aisha. Aisha carries it.
            check("Aisha is asked about Kabir", riya.wanting(besides: A) == [K])
            guard let p = riya.parcel(to: K, by: A) else { return "FAIL no parcel" }
            check("Aisha can't open it", aisha.identity.unwrap(p, card: aisha.card) == nil)
            check("Aisha takes it", aisha.carry(p, from: R)); riya.took(p.letter, carrier: A)
            check("she isn't offered it twice", riya.wanting(besides: A).isEmpty && riya.parcel(to: K, by: A) == nil)
            check("Riya sees who has it", riya.carriers(for: K) == ["Aisha"])
            check("Aisha sees she's carrying one", aisha.carrying.first?.count == 1)
            guard let q = aisha.carried(for: K).first, let (from, d) = kabir.identity.unwrap(q, card: kabir.card),
                var n = try? Wire.decode(Note.self, d)
            else { return (out + ["FAIL Kabir couldn't open it"]).joined(separator: "\n") }
            n.letter = q.letter; kabir.receive(n, from: from, by: A)
            check("Kabir has it, from Riya, via Aisha", kabir.waiting.last.map { $0.by == "Riya" && $0.via == "Aisha" } == true)
            aisha.handedOver(q.letter, receipt: kabir.identity.receipt(q.letter))
            check("nothing left on Aisha's phone", aisha.carried(for: K).isEmpty && aisha.carrying.isEmpty)
            riya.confirmed([Receipt(letter: p.letter, sig: aisha.identity.receipt(p.letter) ?? Data())])
            check("a receipt signed by the wrong person is ignored", riya.letters(for: K).count == 1)
            riya.confirmed(aisha.receipts(for: R)); aisha.passedOn(aisha.receipts(for: R))
            check("the real receipt clears it", riya.letters(for: K).isEmpty && aisha.receipts(for: R).isEmpty)
            let count = kabir.waiting.count; kabir.receive(n, from: from, by: nil)
            check("the same letter twice counts once", kabir.waiting.count == count)

            // Kabir keeps it, so it's posted to his friends.
            check("nobody sees it before Kabir says so", aisha.data.paps?.isEmpty != false)
            guard let k = kabir.waiting.last else { return (out + ["FAIL nothing waiting"]).joined(separator: "\n") }
            kabir.set([k.id], .printed); hand(kabir, aisha); hand(kabir, riya)
            guard let post = aisha.data.paps?.first else { return (out + ["FAIL no post"]).joined(separator: "\n") }
            check("Aisha's feed has Kabir, caught by Riya", post.who == "Kabir" && post.by == "Riya" && post.owner == K)
            check("it's in her feed and on her widget", aisha.feed.contains(post) && aisha.tray.map(\.id) == [post.id])
            aisha.circle(post); hand(aisha, kabir); check("Kabir sees her circle", kabir.circledBy(k.id) == ["Aisha"])
            aisha.circle(post); hand(aisha, kabir); check("and sees it go", kabir.circledBy(k.id).isEmpty)

            // Articles.
            riya.addToDraft([s.id]); riya.draft.headline = "Test"; let a = riya.publish(); hand(riya, kabir)
            check(
                "the article arrives with its photo",
                kabir.theirs.first.map { $0.id == a.id && $0.pics.compactMap(\.file).allSatisfy { kabir.image($0) != nil } } == true)

            // Posting, names, comments and chat, phone to phone with no server.
            if let f = riya.friends.first(where: { $0.id == A }), let g = riya.share([(u, false)], text: "hello", with: [f]) {
                func all() {
                    for _ in 0..<2 { for a in [riya, aisha, kabir] { for b in [riya, aisha, kabir] where a !== b { hand(a, b) } } }
                }
                all(); check("a post arrives with its words", kabir.pap(g.id)?.text == "hello" && kabir.pap(g.id)?.files.isEmpty == false)
                check(
                    "only Aisha is asked, and Kabir isn't told",
                    aisha.asks.count == 1 && kabir.asks.isEmpty && kabir.pap(g.id)?.tags?.isEmpty != false)
                aisha.answer(aisha.asks[0], .yes); all();
                check("her yes reaches everyone, and counts once", kabir.pap(g.id)?.tags?.first?.name == "Aisha" && aisha.pappedBy == 1)
                kabir.remark("nice", on: kabir.pap(g.id)!); all(); check("a comment gets round", aisha.remarks(on: g).first?.by == "Kabir")
                riya.say("hi", to: K); all(); check("a message arrives once", kabir.chat(R).map(\.text) == ["hi"] && kabir.unread(R) == 1)
                riya.takeDown(g.id); all();
                check(
                    "deleting it takes it off every phone",
                    kabir.pap(g.id) == nil && aisha.pap(g.id) == nil && kabir.data.remarks?.isEmpty != false)
            }
            // The worst case: eight photos that are nothing but grain still fit in one note between two phones.
            let grain = UIGraphicsImageRenderer(
                size: CGSize(width: 640, height: 480),
                format: {
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f
                }()
            ).image { c in
                for y in stride(from: 0, to: 480, by: 4) {
                    for x in stride(from: 0, to: 640, by: 4) {
                        UIColor(white: .random(in: 0.2...0.8), alpha: 1).setFill(); c.fill(CGRect(x: x, y: y, width: 4, height: 4))
                    }
                }
            }
            let big = UIGraphicsImageRenderer(
                size: CGSize(width: 2560, height: 1920),
                format: {
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f
                }()
            ).image { _ in grain.draw(in: CGRect(x: 0, y: 0, width: 2560, height: 1920)) }
            check("eight detailed photos fit in one note", (Negative.save(big)?.1.count ?? .max) < Nearby.biggestNote / Negative.most)
            check(
                "a made-up AI label is spotted",
                PostScreen.isMade(Data("x http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia y".utf8))
                    && !PostScreen.isMade(u.jpegData(compressionQuality: 0.5)!))
            var flat: [(Double, Double, Double)] = [], nose = flat
            for n in 0..<256 {
                let x = Double(n % 16), y = Double(n / 16), z = 0.4 + x * 0.004, r = (x - 8) * (x - 8) + (y - 8) * (y - 8)
                flat.append((x, y, z)); nose.append((x, y, z - 0.05 * exp(-r / 18)))
            }
            check("a tilted photo is flat, and a nose isn't", FaceCheck.flatness(flat) < 0.002 && FaceCheck.flatness(nose) > 0.006)

            // Limits, strangers and leaving.
            let stranger = person("Nobody");
            aisha.receive(Note(kind: .photo, jpeg: u.jpegData(compressionQuality: 0.5)), from: stranger.identity.id, by: nil)
            check("strangers can't send anything", aisha.waiting.filter { $0.example != true }.isEmpty)
            aisha.data.carries = false; check("carrying can be turned off", !aisha.carry(p, from: R)); aisha.data.carries = true
            _ = aisha.carry(p, from: R); aisha.data.held?[0].date = .now.addingTimeInterval(-30 * 86400); aisha.dropOld()
            check("old parcels are thrown away", aisha.data.held?.isEmpty == true && aisha.carried(for: K).isEmpty)
            _ = aisha.carry(p, from: R); if let f = aisha.friends.first(where: { $0.id == K }) { aisha.unfriend(f) }
            check(
                "removing a friend removes their photos and parcels", aisha.data.paps?.isEmpty != false && aisha.data.held?.isEmpty == true)

            // A save from before phones had keys.
            var old = Store.Saved(); old.name = "Old"; old.joined = true; old.friends = [Friend(id: "abc", name: "Riya")]
            old.mail = ["abc": [Letter(kind: .photo, ref: UUID())]]
            let back = person("Old");
            if let j = try? JSONEncoder().encode(old), let o = try? JSONDecoder().decode(Store.Saved.self, from: j) { back.data = o }
            back.befriend(riya.identity.card, "Riya")
            check(
                "an old friend gets a key and keeps their mail",
                back.friends.count == 1 && back.friends[0].id == R && back.waitingFor(R).contains { $0.kind == .photo })
            let shelf = WidgetShelf(dir: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
            let item = WidgetShelf.Item(id: UUID(), who: "A", by: "B", date: .now)
            check(
                "widget shelf saves, repeats quietly, and clears",
                shelf.put([item]) { _ in u } && !shelf.put([item]) { _ in u }
                    && shelf.items.first.flatMap(shelf.image) != nil && shelf.put([]) { _ in nil } && shelf.image(item) == nil)
            check("the app can reach the widget's folder", WidgetShelf() != nil)
            return (out + [bad == 0 ? "ALL \(out.count) PASS" : "\(bad) FAILED"]).joined(separator: "\n")
        }
    }
#endif
