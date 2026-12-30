import SwiftUI

/// The example people, in real time: getting their pictures, typing, and taking a moment to answer.
extension Store {
    /// The two whose faces you can see get cut out. It takes a moment, so it happens behind everything else.
    @MainActor func dressCast() async {
        for p in Cast.people {
            guard let a = p.face, friends.first(where: { $0.id == Cast.id(p.name) })?.flip == nil, hasCast else { continue }
            let s = await Task.detached(priority: .utility) { () -> (cut: Data, room: Data)? in
                guard let u = UIImage(named: a), let f = PostScreen.faces(u).max(by: { $0.width < $1.width }) else { return nil }
                let r = CGRect(
                    x: f.minX * u.size.width, y: f.minY * u.size.height, width: f.width * u.size.width, height: f.height * u.size.height)
                return Scissors.crop(u, around: r).flatMap { Scissors.cut([$0]) }
            }.value
            let c = UUID();
            guard let s, let i = data.friends?.firstIndex(where: { $0.id == Cast.id(p.name) }), write(s.cut, c) else { continue }
            data.friends?[i].flip = Flip(cut: c, count: 1, back: p.back)
        }
    }
    /// Plays them out, at the speed people do things.
    @MainActor func playCast() {
        for (n, (f, note, typing)) in cues().enumerated() {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.9 + Double(n) * 0.8)); guard isFriend(f.id) else { return }
                if typing { arrived(f.id, typing: true); try? await Task.sleep(for: .seconds(.random(in: 1.4...2.8))) }
                guard isFriend(f.id) else { return }; withAnimation(.settle) { hearCast(note, from: f) }
                if typing { arrived(f.id, typing: false) }
            }
        }
    }
}
