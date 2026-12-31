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
            check("Aisha can’t open it", aisha.identity.unwrap(p, card: aisha.card) == nil)
            check("Aisha takes it", aisha.carry(p, from: R)); riya.took(p.letter, carrier: A)
            check("she isn’t offered it twice", riya.wanting(besides: A).isEmpty && riya.parcel(to: K, by: A) == nil)
            check("Riya sees who has it", riya.carriers(for: K) == ["Aisha"])
            check("Aisha sees she’s carrying one", aisha.carrying.first?.count == 1)
            guard let q = aisha.carried(for: K).first, let (from, d) = kabir.identity.unwrap(q, card: kabir.card),
                var n = try? Wire.decode(Note.self, d)
            else { return (out + ["FAIL Kabir couldn’t open it"]).joined(separator: "\n") }
            n.letter = q.letter; kabir.receive(n, from: from, by: A)
            check("Kabir has it, from Riya, via Aisha", kabir.waiting.last.map { $0.by == "Riya" && $0.via == "Aisha" } == true)
            aisha.handedOver(q.letter, receipt: kabir.identity.receipt(q.letter))
            check("nothing left on Aisha’s phone", aisha.carried(for: K).isEmpty && aisha.carrying.isEmpty)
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
            check("Aisha’s feed has Kabir, caught by Riya", post.who == "Kabir" && post.by == "Riya" && post.owner == K)
            check("it’s in her feed and on her widget", aisha.feed.contains(post) && aisha.tray.map(\.id) == [post.id])
            aisha.stick("❤️", on: post); hand(aisha, kabir)
            check("Kabir sees that she likes it", kabir.pap(k.id).map { kabir.stuck(on: $0).map(\.by) } == ["Aisha"])
            aisha.stick("❤️", on: post); hand(aisha, kabir); check("and sees it go", kabir.data.remarks?.isEmpty != false)

            // Reactions put somewhere on the photo.
            aisha.stick("🔥", on: post, spot: .init(0.25, 0.8)); hand(aisha, kabir)
            let put = kabir.pap(k.id).flatMap { kabir.stuck(on: $0).first }
            check("a reaction lands where she put it", put?.spot == .init(0.25, 0.8) && put?.byID == A)
            if let r = aisha.mine(on: post) { aisha.move(r, on: post, to: .init(0.6, 0.1)) }; hand(aisha, kabir)
            check("dragging it moves it, and leaves one", kabir.pap(k.id).map { kabir.stuck(on: $0).map(\.spot) } == [.init(0.6, 0.1)])
            aisha.stick("🔥", on: post, spot: .init(0.5, 0.5)); hand(aisha, kabir)
            check("putting the same one somewhere else isn’t taking it back", kabir.pap(k.id).map { kabir.stuck(on: $0).count } == 1)
            if let r = aisha.mine(on: post) { aisha.unsay(r) }; hand(aisha, kabir)
            check("touching your own takes it off, on both phones", aisha.mine(on: post) == nil && kabir.data.remarks?.isEmpty != false)
            var off = Remark.Spot(0.5, 0.5); off.x = 4000; check("a place outside the photo isn’t one", !off.ok)

            // The menu opens on the way up, wherever you are.
            let bar = MenuBar(); (0..<9).forEach { _ in bar.moved(40) }; let down = bar.open
            bar.moved(-3); let nudge = bar.open; bar.moved(-7); let up = bar.open; bar.moved(20)
            check("scrolling up a little opens the menu, and down closes it", !down && !nudge && up && !bar.open)

            // A night is everybody's photos from after six until five.
            let six = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now.addingTimeInterval(-3 * 86400))!
            var party = kabir.data;
            party.paps = [(0.5, "Aisha"), (3, "Riya"), (8, "Aisha"), (12, "Riya"), (-3, "Aisha")].map { h, n in
                Pap(id: UUID(), who: n, owner: n == "Aisha" ? A : R, by: "", date: six.addingTimeInterval(h * 3600), file: UUID())
            }
            let kept0 = kabir.data; kabir.data = party; let evenings = kabir.evenings(); kabir.data = kept0
            check(
                "one night, three photos, two people, and two in the morning still counts",
                evenings.count == 1 && evenings[0].paps.count == 3 && evenings[0].people == ["Aisha", "Riya"] && !evenings[0].mine)

            // Only a head may come out of the sides of a postcard, never what's under it.
            func seen(_ sides: [Double], _ x: Double, _ y: Double) -> Bool {
                let p = PopOut(card: 74, chin: 0.62, hands: 0, sides: sides, top: 0.44).path(
                    in: CGRect(x: 0, y: 0, width: 100, height: 125))
                return p.contains(CGPoint(x: x, y: y))
            }
            let leaning = [0.02, 0.7], middle = [0.2, 0.8]
            check("a head that leans over the side isn’t cut", seen(leaning, 5, 62))
            let arms = [seen(leaning, 5, 80), seen(leaning, 95, 80), seen(middle, 5, 62), seen(middle, 95, 62)]
            check("a shoulder or an arm never comes out", !arms.contains(true))
            check("hair over the top is never cut", seen(middle, 5, 40) && seen(middle, 95, 40))

            // The photo from the face check stays where it was taken.
            aisha.setPortrait(u); hand(aisha, kabir)
            check("nobody gets the face check photo", aisha.data.portrait != nil && kabir.friends.allSatisfy { $0.portrait == nil })
            check("friends still see that it was done", kabir.friends.first { $0.id == A }?.faced != nil)

            // Filming, with the clock the camera uses.
            func film(_ most: Int = 40, seen: (Double) -> Bool) -> (FilmClock, [Int], Bool) {
                var c = FilmClock(100, most: most), counts: [Int] = [], t = 100.0
                while t < 112 {
                    t += 1 / 60.0
                    switch c.see(t, face: seen(t - 100)) {
                    case .lost: return (c, counts, true)
                    case .count(let n): if counts.last != n { counts.append(n) }
                    case .grab: c.took(t, face: seen(t - 100)); if c.worked != nil { return (c, counts, false) }
                    case .wait: break
                    }
                }
                return (c, counts, false)
            }
            let whole = film { _ in true }, blink = film { $0 < 1 || $0 > 2 }, gone = film { $0 < 0.5 }, hidden = film { $0 < 3.6 }
            check("three, two, one, and it films to the end", whole.1 == [3, 2, 1] && whole.0.worked == true && !whole.2)
            check("losing your face for a second doesn’t start it again", blink.0.worked == true && !blink.2)
            check("walking off does", gone.2)
            check("hiding behind your hand while it films is fine", hidden.0.worked == true)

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
                    "only Aisha is asked, and Kabir isn’t told",
                    aisha.asks.count == 1 && kabir.asks.isEmpty && kabir.pap(g.id)?.tags?.isEmpty != false)
                aisha.answer(aisha.asks[0], .yes); all();
                check("her yes reaches everyone, and counts once", kabir.pap(g.id)?.tags?.first?.name == "Aisha" && aisha.pappedBy == 1)
                kabir.remark("nice", on: kabir.pap(g.id)!); all(); check("a comment gets round", aisha.remarks(on: g).first?.by == "Kabir")
                riya.say("hi", to: K); all(); check("a message arrives once", kabir.chat(R).map(\.text) == ["hi"] && kabir.unread(R) == 1)
                // Comments that go back and forth.
                let nice = riya.remarks(on: g).last!
                riya.remark("thank you", on: g, re: nice.id); all()
                if let back = kabir.remarks(on: g).last(where: { $0.re == nice.id }) {
                    kabir.remark("anytime", on: kabir.pap(g.id)!, re: back.id); all()
                }
                check(
                    "answers stay under their comment, even answers to answers",
                    aisha.threads(on: g).first?.answers.map(\.text) == ["thank you", "anytime"])
                aisha.stick("🔥", on: aisha.pap(g.id)!, re: nice.id); all()
                check(
                    "a reaction to a comment gets round, and isn’t one to the photo",
                    kabir.stuck(to: nice, on: g).map(\.by) == ["Aisha"] && kabir.stuck(on: g).isEmpty)
                if let r = kabir.remarks(on: g).first(where: { $0.id == nice.id }) { kabir.reword(r, "very nice"); all() }
                check(
                    "changing your words changes them everywhere",
                    aisha.remarks(on: g).first { $0.id == nice.id }.map { $0.text == "very nice" && $0.edited != nil } == true)
                aisha.reword(nice, "mine now"); all();
                check("but only yours", riya.remarks(on: g).first { $0.id == nice.id }?.text == "very nice")
                if let d = Scissors.written("no", .red), let f = aisha.addSticker(d) {
                    aisha.stick(f, on: aisha.pap(g.id)!); all()
                    check(
                        "a sticker works as a reaction",
                        kabir.stuck(on: g).first?.art?.file.flatMap(kabir.raw)?.isEmpty == false && riya.stuck(on: g).count == 1)
                    if let m = aisha.chat(R).last
                        ?? {
                            aisha.say("hey", to: R); return aisha.chat(R).last
                        }()
                    {
                        all(); aisha.mark(m, f, in: R); all()
                        check("and in a chat", riya.chat(R == A ? K : A).last?.marks?.values.contains { Message.art($0) != nil } == true)
                    }
                }
                kabir.unsay(kabir.remarks(on: g).first { $0.id == nice.id }!); all()
                check("taking a comment back takes everything under it", aisha.said(on: g).isEmpty && aisha.stuck(to: nice, on: g).isEmpty)
                // Naming somebody later.
                if let f = riya.friends.first(where: { $0.id == K }) { riya.addName(f, on: g); all() }
                check(
                    "naming somebody later asks them first",
                    kabir.asks.contains { $0.pap == g.id } && aisha.pap(g.id)?.tags?.contains { $0.id == K && $0.ok } != true)
                // Notes for a day.
                riya.setNow("who’s up", photo: UIImage(named: "tea")); all()
                check(
                    "a note gets there, with its photo",
                    kabir.nows.first.map { $0.now.text == "who’s up" && $0.new && $0.now.file.flatMap(kabir.raw) != nil } == true)
                if let n = kabir.nows.first?.now { kabir.heard(n) }; check("and isn’t new once it’s read", kabir.nows.first?.new == false)
                riya.dropNow(); all(); check("and goes when it’s taken back", kabir.nows.isEmpty)
                check("a day later it’s gone anyway", !Now(text: "old", date: .now.addingTimeInterval(-86500)).isOn)
                riya.setCover(UIImage(named: "hills")); all()
                check("a cover photo reaches your friends", kabir.friends.first { $0.id == R }?.cover.flatMap(kabir.raw) != nil)
                // What the phone works out.
                for i in 0..<6 { riya.say("a\(i)", to: K) }; all(); for i in 0..<6 { kabir.say("b\(i)", to: R) }; all()
                for i in 0..<12 { aisha.say("spam\(i)", to: R) }; all()
                check("talking both ways makes you close, being messaged doesn’t", riya.closest.first?.id == K)
                check("and it fades", (riya.closeness(now: .now.addingTimeInterval(28 * 86400))[K] ?? 9) < (riya.closeness()[K] ?? 0) * 0.3)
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
            check("a tilted photo is flat, and a nose isn’t", FaceCheck.flatness(flat) < 0.002 && FaceCheck.flatness(nose) > 0.006)

            check("a year of made-up people pass, and cheats don’t", quizzes())
            check("the lamp shows on a face, not on a picture of one", lamps())
            // Moving pictures.
            let walk = Flip.path(from: 2, to: 37), jumps = zip(walk, walk.dropFirst() + [walk[0]]).map { abs($0 - $1) }
            check(
                "a boomerang goes there and back without a jump or a wait (\(walk.count) steps)",
                walk.min() == 2 && walk.max() == 37 && jumps.max() == 1
                    && zip(walk, walk.dropFirst(3)).allSatisfy { $0 != $1 || $0 < 6 || $0 > 33 })
            let shaky = (0..<40).map { CGPoint(x: Double($0) * 4 + ($0 % 2 == 0 ? 5 : -5), y: 100) },
                held = zip(shaky, Flip.steady(shaky)).map { Double($0.x) - Double($1.width) }
            // Leaning in halfway, the way people do.
            let lean = (0..<40).map { i in
                let w = 160 + Double(i) * 1.4; return CGRect(x: 280 - w / 2 + Double(i), y: 330 - w * 0.65, width: w, height: w * 1.3)
            }
            let all = Flip.fit(lean, in: CGSize(width: 560, height: 700))
            check(
                "leaning in doesn’t cut off anybody’s hair",
                all.map { r, _ in
                    abs(r.height - r.width * 1.25) < 1 && r.minX >= 0 && r.maxX <= 560.5 && r.maxY <= 700.5
                        && lean.allSatisfy {
                            $0.minX - $0.width * 0.35 >= r.minX && $0.maxX + $0.width * 0.35 <= r.maxX
                                && $0.minY - $0.height * 0.4 >= r.minY
                        }
                } == true)
            check(
                "a shaky hand is taken out, a real move isn’t",
                zip(held, held.dropFirst()).allSatisfy { $1 - $0 > -0.5 && $1 - $0 < 6 } && held[39] - held[0] > 120)
            if let p = UIImage(named: "saree"), let f = PostScreen.faces(p).first {
                let r = CGRect(
                    x: f.minX * p.size.width, y: f.minY * p.size.height, width: f.width * p.size.width, height: f.height * p.size.height)
                let c = Scissors.crop(p, around: r)!, s = Scissors.cut(Array(repeating: c, count: Flip.most))
                check(
                    "somebody is cut out, and it’s small enough to send (\((s?.cut.count ?? 0) / 1000) and \((s?.room.count ?? 0) / 1000) KB)",
                    (s?.cut.count ?? .max) < 2_400_000 && (s?.room.count ?? .max) < 2_400_000)
                let clear = s.flatMap { Flip.frames($0.cut, count: Flip.most, small: true)?.first }.map { corner($0) }
                check(
                    "the background is gone (\(clear ?? -1)), and it comes back (\(s.flatMap { Flip.frames($0.room, count: Flip.most, small: true)?.first }.map { corner($0) } ?? -1))",
                    clear == 0 && s.flatMap { Flip.frames($0.room, count: Flip.most, small: true)?.first }.map { corner($0) } == 255)
                if let s {
                    riya.setFlip(s, count: Flip.most, live: true); riya.back(.room); riya.announce(faces: true)
                    for _ in 0..<2 { hand(riya, aisha) }
                    let g = aisha.friends.first { $0.id == R }?.flip
                    check(
                        "a friend gets the picture you chose, not both",
                        g?.back == .room && g?.cut == nil && g?.file.flatMap(aisha.raw) == s.room)
                    riya.announce(); hand(riya, aisha)
                    check("news without a picture keeps the picture", aisha.friends.first { $0.id == R }?.flip == g)
                    aisha.post([Letter(kind: .wave, ref: UUID())], to: R); hand(aisha, riya);
                    let sent = riya.data.mail?.values.flatMap { $0 }.contains { $0.text == "faces" }
                    check("a friend on a new phone gets your picture again", sent == true)
                    check(
                        "a sheet of the wrong size is refused",
                        Flip.frames(s.cut, count: 3, small: true) == nil && Flip.frames(Data([1, 2, 3]), count: 16, small: true) == nil)
                }
            }
            // The same person on two days, and somebody else.
            if let a = UIImage(named: "seaside")?.cgImage, let b = UIImage(named: "redcup")?.cgImage,
                let c = UIImage(named: "saree")?.cgImage
            {
                let x = FaceMatch.numbers(a), y = FaceMatch.numbers(b), z = FaceMatch.numbers(c)
                let one = x.flatMap { x in y.map { FaceMatch.score(x, $0) } } ?? -9,
                    two = x.flatMap { x in z.map { FaceMatch.score(x, $0) } } ?? 9
                check(
                    "two photos of one person match (\(Int(one * 100))), and a stranger doesn’t (\(Int(two * 100)))",
                    one > FaceMatch.same && two < FaceMatch.same)
            }
            check("nobody is compared unless they turned it on", aisha.findable.isEmpty)
            riya.data.find = true; riya.announce(); hand(riya, aisha)
            check("turning it on reaches friends", aisha.friends.first { $0.id == R }?.find == true)
            riya.data.find = nil; riya.announce(); hand(riya, aisha)
            check("turning it off reaches them too", aisha.findable.isEmpty)
            // The example people.
            let crew = Store(); crew.data.name = "Riya"; crew.data.joined = true; crew.bringCast()
            check(
                "everyone arrives, with photos and chats",
                crew.friends.count == Cast.people.count && crew.feed.count == Cast.posts.count + Cast.night.count + 1
                    && crew.unreadChats == 1)
            check("asks if it’s you", crew.asks.count == 1); if let a = crew.asks.first { crew.answer(a, .yes) }
            _ = crew.cues(); check("saying yes puts your name on it", crew.withMe.count == 1)
            let A1 = Cast.id("Aisha"); crew.say("are you there?", to: A1)
            check("a message is on its way", crew.isWaiting(crew.chat(A1).last!, for: A1))
            let heard = crew.cues(); heard.forEach { crew.hearCast($0.1, from: $0.0) }
            check("and they answer", crew.chat(A1).last?.mine == false && crew.waitingFor(A1).isEmpty)
            if let u = UIImage(named: "thali"), let p = crew.share([(u, false)], text: "lunch", with: [crew.friends[1]]) {
                crew.cues().forEach { crew.hearCast($0.1, from: $0.0) }
                check(
                    "they react to your photo, and say yes to being named",
                    !crew.stuck(on: p).isEmpty && crew.own.first?.tags?.first?.ok == true)
            }
            let real = Store.withoutCast(crew.data);
            check(
                "none of it is backed up",
                real.friends?.isEmpty == true && real.paps?.isEmpty == true && real.issues?.isEmpty == true && real.own?.count == 1)
            crew.dropExamples();
            check(
                "they leave without a trace",
                crew.friends.isEmpty && crew.data.paps?.isEmpty != false && crew.data.remarks?.isEmpty != false
                    && crew.data.chats?.isEmpty != false && crew.issues.isEmpty)
            // The front page.
            let front = person("Front"); front.bringCast(); let fronts = (0..<5).compactMap { _ in front.nextFront() }
            check("five openings, five different photos", Set(fronts).count == 5)
            check("nobody’s photo is lost by the order", Set(front.ranked.map(\.id)) == Set(front.feed.map(\.id)))
            check(
                "people you might know aren’t people you know",
                !front.known.isEmpty && front.known.allSatisfy { !front.isFriend($0.id) && !$0.through.isEmpty })
            check(
                "searching for a name finds them", !front.search("aisha", labels: [:]).isEmpty && front.search("qwxz", labels: [:]).isEmpty)
            // Choosing the good ones.
            func shot(_ i: Int, _ at: Double, _ good: Double, _ p: [Swift.Float], useful: Bool = false) -> Judge.Look {
                Judge.Look(id: "\(i)", date: Date(timeIntervalSince1970: at), good: good, print: p, useful: useful)
            }
            let same: [Swift.Float] = [1, 0, 0], other: [Swift.Float] = [0, 1, 0], third: [Swift.Float] = [0, 0, 1]
            let best = Judge.best(
                [
                    shot(1, 0, 0.6, same), shot(2, 3, 0.7, same), shot(3, 6, 0.5, same), shot(4, 900, 0.3, other),
                    shot(5, 1800, 0.9, third, useful: true),
                ], most: 8)
            check("one of each moment, the best one, and no receipts", best.map(\.id) == ["2", "4"])
            let h = 3600.0, nights = Judge.outings([0, 1, 2, 9, 10].map { ("\($0)", Date(timeIntervalSince1970: $0 * h)) })
            check("a long gap starts another night", nights.map(\.count) == [2, 3])
            // Stickers.
            if let d = Scissors.written("no", .red) { for _ in 0..<40 { crew.addSticker(d) } }
            check("forty stickers, no limit", crew.stickers.count == 40); crew.bringCast()
            if let f = crew.stickers.first {
                crew.send(f, to: Cast.id("Dev")); let m = crew.chat(Cast.id("Dev")).last;
                check(
                    "a sent sticker shows here, and travels",
                    m?.flip?.file == m?.file && m?.file.flatMap(crew.raw) != nil && m?.flip?.sticker == true)
            }
            if let f = crew.stickers.first { crew.peel(f) }; check("and one can go", crew.stickers.count == 39)
            check("something in a photo can be cut out", UIImage(named: "redcup").flatMap(Scissors.sticker) != nil)
            // Going back to film: the exact thing that used to send you round in circles.
            check(
                "filming again waits for the depth camera",
                FaceCheck.ready(still: 15, solid: 3, flat: 0, waited: 0.3, quick: true) == .no
                    && FaceCheck.ready(still: 30, solid: 7, flat: 0, waited: 0.8, quick: true) == .yes)
            check(
                "a flat face still doesn’t pass",
                FaceCheck.ready(still: 99, solid: 0, flat: 20, waited: 9, quick: true) == .far
                    && FaceCheck.ready(still: 99, solid: 0, flat: 0, waited: 9, quick: false) == .far)
            // Faces on photos.
            let was = riya.data.remarks, here = Pap.examples(.now)[0]
            riya.stick("🔥", on: here); riya.stick("🫠", on: here)
            check("one reaction each, the latest", riya.stuck(on: here).filter { $0.byID == R }.map(\.text) == ["🫠"])
            riya.stick("🫠", on: here); check("the same again takes it off", riya.mine(on: here) == nil && riya.data.remarks == was)
            check(
                "emoji are emoji", "🔥".isEmoji && "👨‍👩‍👧".isEmoji && "🇮🇳".isEmoji && !"7".isEmoji && !"a".isEmoji && !"🔥🔥".isEmoji && !"".isEmoji
            )
            aisha.arrived(R, typing: true); check("a friend can be here, a stranger can’t", aisha.isHere(R)?.typing == true);
            aisha.arrived("nobody", typing: true); check("not even for a moment", aisha.present.count == 1)
            // Chat that does more than words.
            riya.say("hello", to: A); hand(riya, aisha); var line = riya.chat(A).last!
            riya.mark(line, "🔥", in: A); hand(riya, aisha); aisha.mark(aisha.chat(R).last!, "😂", in: R); hand(aisha, riya)
            check(
                "both can react",
                aisha.chat(R).last?.marks == ["them": "🔥", "me": "😂"] && riya.chat(A).last?.marks == ["me": "🔥", "them": "😂"])
            riya.mark(riya.chat(A).last!, "🦑", in: A); hand(riya, aisha);
            check("any emoji works", aisha.chat(R).last?.marks?["them"] == "🦑")
            riya.mark(riya.chat(A).last!, "face", in: A); hand(riya, aisha);
            check("and your own face", aisha.chat(R).last?.marks?["them"] == "face")
            aisha.touched(Note(kind: .touch, ref: line.id, text: "mark:rude words"), in: R, mine: false);
            check("but not words", aisha.chat(R).last?.marks?["them"] == "face")
            riya.mark(riya.chat(A).last!, "face", in: A); hand(riya, aisha)
            check("the same one twice takes it off", aisha.chat(R).last?.marks == ["me": "😂"])
            riya.reword(line, "hello you", in: A); hand(riya, aisha)
            check("changed words get there, and say so", aisha.chat(R).last?.text == "hello you" && aisha.chat(R).last?.edited == true)
            aisha.touched(Note(kind: .touch, ref: line.id, text: "unsend"), in: R, mine: true)
            check("you can’t unsend somebody else’s", aisha.chat(R).last?.id == line.id)
            if let u = UIImage(named: "saree") {
                riya.send(u, to: A, reply: line.id); hand(riya, aisha); let got = aisha.chat(R).last
                check(
                    "a photo arrives, as an answer",
                    got?.reply == line.id && got?.file.flatMap(aisha.raw) == riya.chat(A).last?.file.flatMap(riya.raw))
                let f = got?.file; riya.unsend(riya.chat(A).last!, in: A); hand(riya, aisha)
                check(
                    "unsending takes it off both phones, photo and all",
                    aisha.chat(R).last?.id == line.id && f.flatMap(aisha.raw) == nil && riya.chat(A).last?.id == line.id)
            }
            if let f = riya.data.flip {
                riya.send(f, to: A); hand(riya, aisha);
                check("your face goes as a sticker", aisha.chat(R).last?.flip?.count == f.count && aisha.chat(R).last?.flip?.file != nil)
            }
            riya.say("oops", to: A); line = riya.chat(A).last!; riya.unsend(line, in: A)
            check("unsent before it left, so it never leaves", riya.waitingFor(A).allSatisfy { $0.ref != line.id })
            let late = Message(text: "late"); aisha.touched(Note(kind: .touch, ref: late.id, text: "unsend"), in: R, mine: false);
            aisha.hear(Note(kind: .chat, message: late), in: R, mine: false)
            check("a message that arrives after it was unsent stays away", aisha.chat(R).allSatisfy { $0.id != late.id })
            // Limits, strangers and leaving.
            let stranger = person("Nobody");
            aisha.receive(Note(kind: .photo, jpeg: u.jpegData(compressionQuality: 0.5)), from: stranger.identity.id, by: nil)
            check("strangers can’t send anything", aisha.waiting.filter { $0.example != true }.isEmpty)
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
            check("the app can reach the widget’s folder", WidgetShelf() != nil)
            return (out + [bad == 0 ? "ALL \(out.count) PASS" : "\(bad) FAILED"]).joined(separator: "\n")
        }
    }
#endif

#if DEBUG
    extension Rehearsal {
        /// How see-through the top corner is.
        static func corner(_ g: CGImage) -> Int {
            var p = [UInt8](repeating: 0, count: 4)
            let c = CGContext(
                data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(g, in: CGRect(x: -3, y: -CGFloat(g.height) + 4, width: CGFloat(g.width), height: CGFloat(g.height))); return Int(p[3])
        }
        /// Acts out a movement: rest, ease into it, hold, ease back.
        private static func act(_ q: inout FaceQuiz, _ t: inout Double, _ base: Look, _ moves: [FaceQuiz.Move]) -> FaceQuiz.Event {
            var last = FaceQuiz.Event.wait
            for i in 0..<66 {
                let k = i < 26 ? 0 : i < 38 ? Double(i - 26) / 12 : i < 48 ? 1 : max(0, 1 - Double(i - 48) / 12); var l = base
                for m in moves {
                    switch m {
                    case .left: l.yaw += 0.6 * k;
                    case .right: l.yaw -= 0.6 * k;
                    case .up: l.pitch += 0.4 * k;
                    case .down: l.pitch -= 0.4 * k;
                    case .tilt: l.roll += 0.4 * k;
                    case .smile: l.smile += 0.6 * k;
                    case .blink: l.shut += 0.8 * k;
                    case .brows: l.brows += 0.6 * k;
                    case .open: l.open += 0.7 * k;
                    case .tongue: l.tongue += 0.9 * k
                    }
                }
                t += 1.0 / 60; let e = q.see(l, t); if e != .wait { last = e }; if [.jumped, .wrong, .slow].contains(e) { return e }
            }
            return last
        }
        private static func people(_ s: FaceQuiz.Step) -> [FaceQuiz.Move] {
            switch s {
            case .one(let m): [m];
            case .both(let a, let b): [a, b];
            case .light: []
            }
        }
        static func quizzes() -> Bool {
            var ok = true
            for n in 0..<365 {
                let base = Look(
                    yaw: .random(in: -0.1...0.1), pitch: .random(in: -0.3...0.2), roll: .random(in: -0.12...0.12),
                    smile: .random(in: 0...0.2), shut: .random(in: 0...0.2), brows: .random(in: 0...0.15))
                // Somebody real, doing what they're asked.
                var q = FaceQuiz(quick: n % 5 == 0), t = 0.0, end = FaceQuiz.Event.wait
                for _ in 0..<12 where end != .finished {
                    if q.step == .light { q.lit(n % 3 != 0, t); continue }; end = act(&q, &t, base, q.step.map(people) ?? [])
                }
                ok = ok && end == .finished
                // Somebody still lifting the phone when it starts.
                var up = FaceQuiz(); t = 0; end = .wait
                for i in 0..<40 {
                    var l = base; l.pitch -= 0.5 * (1 - Double(i) / 40); l.yaw += 0.2 * (1 - Double(i) / 40); t += 1.0 / 60;
                    _ = up.see(l, t)
                }
                for _ in 0..<12 where end != .finished {
                    if up.step == .light { up.lit(true, t); continue }; end = act(&up, &t, base, up.step.map(people) ?? [])
                }
                ok = ok && end == .finished
                // A recording of somebody else's check, played to this one.
                var r = FaceQuiz(), tape = FaceQuiz(); t = 0; end = .wait
                while tape.at < 1, let s = tape.step { if s == .light { break }; _ = act(&tape, &t, base, people(s)) }
                let film = (0..<8).map { _ in FaceQuiz().steps.flatMap(people) }.flatMap { $0 }; t = 0
                for m in film.prefix(7) where end != .finished {
                    if r.step == .light { r.lit(false, t); continue }; end = act(&r, &t, base, [m])
                }
                if end == .finished { lucky += 1 }
                // A frozen face, and one that jumps.
                var z = FaceQuiz(); t = 0; var froze = FaceQuiz.Event.wait
                for _ in 0..<2400 where froze == .wait || froze == .swapped {
                    t += 1.0 / 60; froze = z.see(base, t); if z.step == .light { z.lit(false, t) }
                }
                ok = ok && froze == .slow
                var j = FaceQuiz(); t = 0; for _ in 0..<30 { t += 1.0 / 60; _ = j.see(base, t) }; var far = base; far.yaw += 0.9;
                ok = ok && j.see(far, t + 1.0 / 60) == .jumped
            }
            // Seven random movements shouldn't get anyone through more than very rarely.
            return ok && lucky <= 7
        }
        private static var lucky = 0
        static func lamps() -> Bool {
            var real = 0, flat = 0
            for _ in 0..<200 {
                let shown = Lamp().order.map { Lamp.colours[$0] }, skin = SIMD3(150.0, 105, 85)
                func noise() -> SIMD3<Double> { .init(.random(in: -0.8...0.8), .random(in: -0.8...0.8), .random(in: -0.8...0.8)) }
                if Lamp.match(shown, shown.map { skin + skin * $0 * 0.06 + noise() }) { real += 1 }
                if Lamp.match(shown, shown.map { _ in skin + noise() }) { flat += 1 }
            }
            return real >= 190 && flat <= 20
        }
    }
#endif
