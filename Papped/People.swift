import SwiftUI

/// Everyone is a magazine that other people shoot.
struct Person: Identifiable, Equatable {
    var id: String
    var name: String
    var pappedBy: Int
    var caught: Int
    var line: String
    var photos: [Print]
    var isSample = false
}

extension Sample {
    private static func p(_ who: String, _ a: String, _ by: String, _ back: String, _ x: CGFloat = 0.5, _ y: CGFloat = 0.4) -> Print { Print(id: who + a, asset: a, caption: "\(who), by \(by)", back: back, by: by, focus: .init(x: x, y: y)) }
    static let people = [
        Person(id: "s-kabir", name: "Kabir", pappedBy: 41, caught: 28, line: "Lost the bet. Again.", photos: [p("Kabir", "kabir", "Meera", "Pay up.", 0.5, 0.25), p("Kabir", "feast", "Riya", "Ate all of it.", 0.6, 0.5)], isSample: true),
        Person(id: "s-meera", name: "Meera", pappedBy: 33, caught: 52, line: "Almost too fast for Kabir.", photos: [p("Meera", "meera", "Kabir", "Did not see me\nuntil the flash.", 0.5, 0.35), p("Meera", "flowers", "Aisha", "Hiding, badly.", 0.38, 0.6)], isSample: true),
        Person(id: "s-dev", name: "Dev", pappedBy: 19, caught: 7, line: "Late, as always.", photos: [p("Dev", "walk", "Aisha", "Did not even stop.", 0.6, 0.8)], isSample: true),
        Person(id: "s-aisha", name: "Aisha", pappedBy: 2, caught: 64, line: "Still at large.", photos: [p("Aisha", "hands", "Dev", "One of two photos\nin existence.", 0.46, 0.5)], isSample: true)]
}

struct MagazineCover: View {
    let title: String
    let photo: Print?
    let line: String
    let sub: String
    let size: CGSize
    let top: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            Group { if let photo { Photo(print: photo) } else { LinearGradient(colors: [.envelope, Color(red: 0.86, green: 0.55, blue: 0.12)], startPoint: .top, endPoint: .bottom) } }
                .visualEffect { v, g in v.offset(y: max(0, -g.frame(in: .scrollView).minY) * 0.35).scaleEffect(1 + max(0, g.frame(in: .scrollView).minY) / 900, anchor: .bottom) }
            if photo != nil { LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.3), .init(color: .clear, location: 0.52), .init(color: .black.opacity(0.76), location: 0.88)], startPoint: .top, endPoint: .bottom) }
            Text(title).font(.fig(112, .semibold)).tracking(-7).lineLimit(1).minimumScaleFactor(0.35).foregroundStyle(Color.flashRed).frame(maxWidth: .infinity).frame(height: 108).padding(.horizontal, 18).padding(.top, top + 44)
            VStack(alignment: .leading, spacing: 10) { Text(line).font(.fig(50)).tracking(-1.8).lineSpacing(-6); Text(sub).font(.fig(17)) }
                .foregroundStyle(photo == nil ? Color.ink : Color.card).padding(.horizontal, 20).padding(.bottom, 120).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }.frame(width: size.width, height: size.height).clipped()
    }
}

struct BigNumber: View {
    let n: Int, title: String, sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.fig(22)); Text("\(n)").font(.fig(112)).tracking(-6).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Color.flashRed).frame(height: 112)
            Text(sub).font(.fig(16, .regular)).foregroundStyle(Color.soft)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// A row of covers. The one in front is lit, the rest wait.
struct Newsstand: View {
    let people: [Person]
    let width: CGFloat
    var open: (Person) -> Void
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(people) { p in
                    Button { open(p) } label: {
                        ZStack(alignment: .topLeading) {
                            if let c = p.photos.first { Photo(print: c) } else { Color.envelope }
                            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(p.photos.isEmpty ? 0 : 0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                            Text(p.name).font(.fig(78, .semibold)).tracking(-5).lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(Color.flashRed).frame(maxWidth: .infinity).padding(.horizontal, 10)
                            Text("Papped by \(p.pappedBy)").font(.fig(21)).foregroundStyle(p.photos.isEmpty ? Color.ink : Color.card).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        }.frame(width: width * 0.7, height: width * 0.94).clipped()
                    }.buttonStyle(.plain).accessibilityLabel("\(p.name), papped by \(p.pappedBy) people")
                        .scrollTransition(.interactive, axis: .horizontal) { v, t in v.scaleEffect(1 - abs(t.value) * 0.09).brightness(-abs(t.value) * 0.32) }
                }
            }.scrollTargetLayout()
        }.contentMargins(.horizontal, width * 0.15, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
    }
}

struct PeopleScreen: View {
    @Environment(Store.self) private var store
    @ObservedObject var nearby: Nearby
    let size: CGSize
    let top: CGFloat
    var back: () -> Void
    var open: (Person) -> Void

    var body: some View {
        let near = nearby.peers.filter { !store.isFriend($0.id) }
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("People").font(.fig(84)).tracking(-4.6).padding(.horizontal, 20).padding(.top, top + 56)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Around you now").font(.fig(34)).tracking(-0.9)
                        if near.isEmpty {
                            Text("Ask a friend to open Papped next to you. They'll show up here.").font(.fig(18)).padding(.top, 8)
                        }
                        ForEach(near) { p in
                            HStack {
                                Text(p.name).font(.pen(46)).lineLimit(1).minimumScaleFactor(0.6); Spacer()
                                Button { nearby.add(p) } label: { Text(nearby.asking.contains(p.id) ? "Asked" : "Add").font(.fig(17)).foregroundStyle(Color.paper).padding(.horizontal, 22).frame(minHeight: 46).background(Color.ink, in: Capsule()) }.buttonStyle(.plain).disabled(nearby.asking.contains(p.id))
                            }.frame(height: 72).transition(.opacity)
                        }
                    }.padding(22).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).background(Color.envelope).padding(.top, 26).animation(.settle, value: near)
                    Text("Your friends").font(.fig(34)).tracking(-0.9).padding(.horizontal, 22).padding(.top, 48)
                    if store.friends.isEmpty { Text("Nobody yet. You add each other in person, so every one of them is real.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22).padding(.top, 8) }
                    ForEach(store.friends) { f in
                        let wait = store.waitingFor(f.id).count, here = nearby.peers.contains { $0.id == f.id }
                        Button { open(store.person(f)) } label: {
                            VStack(spacing: 0) {
                                HStack { Text(f.name).font(.pen(46)).lineLimit(1); Spacer(); Text(wait > 0 ? (here ? "Handing over \(wait)" : "\(wait) to hand over") : here ? "Next to you" : "").font(.fig(16, .regular)).foregroundStyle(Color.soft); Image(systemName: "chevron.right").foregroundStyle(Color.soft) }.frame(height: 72)
                                Rectangle().fill(Color.ink.opacity(0.35)).frame(height: 1)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).padding(.horizontal, 22)
                            .contextMenu { Button("Remove friend", role: .destructive) { withAnimation(.settle) { store.unfriend(f) } } }
                    }
                    Text("On the newsstand").font(.fig(34)).tracking(-0.9).padding(.horizontal, 22).padding(.top, 56)
                    Text("Made-up people, here until yours arrive.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 24)
                    Newsstand(people: Sample.people, width: size.width, open: open).padding(.bottom, 90)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).background(Color.paper)
        } glass: { Bar(top: top, back: back) { EmptyView() } }
    }
}

struct PersonScreen: View {
    @Environment(Store.self) private var store
    let person: Person
    let size: CGSize
    let top: CGFloat
    var back: () -> Void
    var show: (Print) -> Void
    var body: some View {
        let looking = store.lookouts.contains(person.name)
        Page {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MagazineCover(title: person.name, photo: person.photos.first, line: person.line, sub: "Papped by \(person.pappedBy) \(person.pappedBy == 1 ? "person" : "people")", size: size, top: top)
                    HStack(alignment: .top, spacing: 0) { BigNumber(n: person.pappedBy, title: "Papped by", sub: "different people"); BigNumber(n: person.caught, title: "Caught", sub: "different people") }.padding(.horizontal, 22).padding(.vertical, 48)
                    ForEach(Array(person.photos.enumerated()), id: \.element.id) { i, p in
                        let w = size.width * (i % 2 == 0 ? 0.84 : 0.66)
                        Button { show(p) } label: { PrintCard(print: p, height: (w - 20) * 1.24) }.buttonStyle(.plain).frame(width: w).frame(maxWidth: .infinity, alignment: i % 2 == 0 ? .leading : .trailing).padding(.horizontal, 20).padding(.bottom, 48).burnIn()
                    }
                    Color.clear.frame(height: 90)
                }.foregroundStyle(Color.ink)
            }.scrollIndicators(.hidden).background(Color.paper)
        } glass: {
            ZStack(alignment: .bottom) {
                Bar(top: top, back: back) { EmptyView() }
                Button { withAnimation(.settle) { store.look(person.name, !looking) } } label: { Text(looking ? "On your lookout" : "Look out for \(person.name)").font(.fig(18)).foregroundStyle(looking ? Color.ink : Color.paper).padding(.horizontal, 22).frame(minHeight: 46).contentTransition(.opacity) }
                    .buttonStyle(.glassProminent).tint(looking ? .envelope : .ink).padding(.bottom, 40).sensoryFeedback(.selection, trigger: looking)
            }
        }
    }
}
