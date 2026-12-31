import SwiftUI

/// What friends did for you while you were away. Three at most, each one opens the photo it's about, and once you've seen them they're gone.
struct SinceYouLeft: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let news: [News]
    @State private var all = false
    @State private var felt = false
    var body: some View {
        let show = all ? news : Array(news.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text("Since you left").font(.fig(27)).tracking(-0.7).padding(.bottom, 10).floatIn()
            ForEach(Array(show.enumerated()), id: \.element.id) { i, n in
                let p = n.pap.flatMap(store.pap)
                Button {
                    if let p { router.go(.pap(p)) } else { router.who(n.who, n.name, store) }
                } label: {
                    HStack(spacing: 14) {
                        FaceStamp(store.friends.first { $0.id == n.who }.map(FaceStamp.Who.friend) ?? .letter(n.name), size: 50)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(line(n)).font(.fig(18)).tracking(-0.2).lineLimit(2).multilineTextAlignment(.leading)
                            if let q = quote(n) { Text(q).font(.pen(29)).lineLimit(1).minimumScaleFactor(0.7) }
                        }
                        Spacer(minLength: 6)
                        if let p {
                            Photo(print: p.pic.print()).frame(width: 46, height: 58).padding(3).padding(.bottom, 5).background {
                                Stock(.card).shadow(color: .ink.opacity(0.3), radius: 4, y: 2)
                            }.rotationEffect(.degrees(i % 2 == 0 ? 3 : -2.5))
                        }
                    }.padding(.vertical, 9).contentShape(Rectangle())
                }.buttonStyle(Dips()).floatIn(Double(i) * 0.07)
            }
            if news.count > 3, !all {
                Button("and \(news.count - 3) more") {
                    withAnimation(.settle) { all = true }; Feel.play(.page)
                }.font(.pen(29)).foregroundStyle(
                    Color.pencil
                ).frame(minHeight: 44)
            }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 14).onScrollVisibilityChange(
            threshold: 0.4
        ) { v in
            guard v, !felt else { return }; felt = true
            for i in 0..<min(3, news.count) { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.09) { Feel.patter(i) } }
        }
    }
    private func line(_ n: News) -> String {
        switch n.kind {
        case .kept: "\(n.name) kept the one you took."
        case .said: "\(n.name) said"
        case .stuck: "\(n.name) put \(n.text) on yours."
        case .answered: "\(n.name) replied to you"
        case .named: "\(n.name) said yes, their name’s on it."
        case .pulled: "\(n.name) took a photo of theirs down. Only you have it now."
        case .joined: "\(n.name) is here now."
        }
    }
    private func quote(_ n: News) -> String? { n.kind == .said || n.kind == .answered ? n.text : nil }
}
/// Presses in a little, like a card on a soft table.
struct Dips: ButtonStyle {
    var by = 0.975
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? by : 1).animation(.spring(duration: 0.22, bounce: 0.3), value: c.isPressed).feel(
            c.isPressed, on: .press)
    }
}

/// "Is this your Kabir?" Photos you took before they were here, handed over with one yes.
struct OwedCard: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    let friend: Friend
    let shots: [Shot]
    @State private var gone = false
    var body: some View {
        let n = shots.count, w = screen.size.width
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Is this\nyour \(shots[0].who)?").font(.fig(44)).tracking(-1.8).lineHeight(.multiple(factor: 0.98)).lineLimit(2)
                    .minimumScaleFactor(0.6)
                Spacer(); WhoButton(id: friend.id, name: friend.name) { FaceStamp(friend: friend, size: 64) }
            }
            Text(
                n == 1
                    ? "You have a photo of them, from before they were here." : "You have \(n) photos of them, from before they were here."
            )
            .font(.fig(18, .regular)).padding(.top, 12)
            // A small stack, which goes to them when you say so.
            ZStack {
                ForEach(Array(shots.prefix(4).enumerated().reversed()), id: \.element.id) { i, s in
                    Photo(print: store.print(s)).frame(width: w * 0.36, height: w * 0.45).padding(8).padding(.bottom, 18).background {
                        Stock(.card).shadow(color: .black.opacity(0.28), radius: 8, y: 5)
                    }.rotationEffect(.degrees([-3, 5, -8, 10][i])).offset(
                        x: CGFloat([0, 34, -36, 60][i]), y: CGFloat(i) * -4
                    )
                    .offset(x: gone ? w : 0, y: gone ? -160 : 0).animation(
                        .timingCurve(0.5, 0, 0.3, 1, duration: 0.5).delay(Double(i) * 0.09), value: gone)
                }
            }.frame(maxWidth: .infinity).padding(.vertical, 26)
            Button("Hand \(n == 1 ? "it" : "them") over") {
                guard !gone else { return }; gone = true
                for i in 0..<min(4, n) { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.09) { Feel.play(.send) } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    withAnimation(.settle) { store.handOver(shots, to: friend) }; Feel.play(.done)
                }
            }.buttonStyle(InkButton())
            Button("That’s somebody else") { withAnimation(.settle) { store.notThem(shots, friend) } }.font(.fig(17)).buttonStyle(Dips())
                .frame(
                    maxWidth: .infinity, minHeight: 50)
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 14).background { Stock(.envelope) }
            .clipped()
    }
}

/// One old photo at the very end. Never a second one, and never somebody you're not friends with any more.
struct LookBack: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let shot: Shot
    let friend: Friend?
    var body: some View {
        let w = screen.size.width
        VStack(alignment: .leading, spacing: 0) {
            Text(shot.date.ago).font(.fig(40)).tracking(-1.6).lineLimit(2).minimumScaleFactor(0.7).floatIn()
            Text(shot.ofMe ? "You, caught by \(shot.by)." : "\(shot.who), caught by you.").font(.fig(18, .regular)).padding(.top, 4)
                .floatIn(0.06)
            Button {
                router.go(.photo(store.print(shot)))
            } label: {
                Photo(print: store.print(shot)).frame(width: w * 0.64, height: w * 0.78).padding(11).padding(.bottom, 30).background {
                    Stock(.card).shadow(color: .black.opacity(0.32), radius: 14, y: 9)
                }.rotationEffect(.degrees(2))
            }.buttonStyle(Dips()).zoomFrom(store.print(shot).id).frame(maxWidth: .infinity).padding(.vertical, 28).floatIn(
                0.1, y: 50, turn: -3)
            if let f = friend, f.reachable {
                Button("Send it to \(f.name)") {
                    router.enclose = shot.id; router.go(.chat(f.id))
                }.buttonStyle(InkButton()).floatIn(0.15)
            }
        }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 44).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Stock(.envelope)
            }.onAppear { store.lookedBack(shot) }
    }
}
extension Date {
    /// "Five weeks ago." The way you'd say it, not a number of days.
    var ago: String {
        let d = Int(-timeIntervalSinceNow / 86400), f = NumberFormatter(); f.numberStyle = .spellOut
        func say(_ n: Int, _ unit: String) -> String {
            (n == 1 ? "A \(unit)" : "\(f.string(from: n as NSNumber)?.capitalizedFirst ?? "\(n)") \(unit)s") + " ago."
        }
        return d < 60
            ? say(max(1, d / 7), "week")
            : d < 350 ? say(Int((Double(d) / 30.4).rounded()), "month") : say(max(1, Int((Double(d) / 365).rounded())), "year")
    }
}
/// Said once, when the first real friend arrives.
struct CastGone: View {
    @Environment(Store.self) private var store
    let name: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(name)’s here.").font(.fig(40)).tracking(-1.6)
            Text("So the example people have gone home. If you miss them, they’re in Settings.").font(.fig(18, .regular))
            Button("OK") { withAnimation(.settle) { store.data.instead = nil } }.font(.fig(17)).buttonStyle(.glass)
        }.foregroundStyle(Color.ink).padding(22).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).background {
            Stock(.envelope)
        }.padding(.top, 24)
    }
}
