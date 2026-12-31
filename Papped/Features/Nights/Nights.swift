import Photos
import SwiftUI

/// Your nights out: the good photos from each, already found; what's on; what you were doing a year ago; and a way to look for anything.
struct NightsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(Eye.self) private var eye
    @Environment(\.screen) private var screen
    @Environment(\.scenePhase) private var phase
    @State private var find = ""
    @State private var allowed = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    var body: some View {
        Page {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("Nights").font(.fig(84)).tracking(-4.6).padding(.horizontal, 20)
                    FindBox(text: $find, prompt: "Beach, Kabir, last Saturday").padding(.horizontal, 20).padding(.top, 8)
                    if find.trimmed.isEmpty {
                        ForEach(nights.prefix(3)) { EveningCard(night: $0) }
                        good
                        if let t = eye.then { NightCard(night: t, note: "This week, back then.").padding(.top, 20) }
                        people
                    } else {
                        found
                    }
                    Color.clear.frame(height: 60)
                }.foregroundStyle(Color.ink)
            }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden).onPaper()
        } glass: {
            EmptyView()
        }
        .task(id: "\(allowed.rawValue)\(phase == .active)") {
            allowed = PHPhotoLibrary.authorizationStatus(for: .readWrite);
            if phase == .active, store.data.noNights != true { await eye.look() }
        }
        .task(id: store.feed.count) { await eye.read(store) }
        #if DEBUG
            .task { if Camera.isTest, Camera.testScreen == "find" { try? await Task.sleep(for: .milliseconds(300)); find = "beach" } }
        #endif
    }
    private var nights: [Evening] { store.evenings() }
    @ViewBuilder private var good: some View {
        if allowed == .authorized || allowed == .limited || Camera.isTest {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(store.data.noNights == true ? [] : eye.nights) { NightCard(night: $0) }
                if eye.nights.isEmpty, eye.busy || nights.isEmpty {
                    Text(
                        eye.busy
                            ? "Going through your last few weeks"
                            : "Take five or more photos on a night out. The good ones show up here."
                    ).font(.pen(32))
                        .foregroundStyle(Color.soft).padding(.horizontal, 22)
                }
            }.padding(.top, 28)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text("The good ones,\nalready found.").font(.fig(44)).tracking(-1.8).lineHeight(.multiple(factor: 0.98))
                Text(
                    "Papped can go through your last few weeks and find up to eight worth posting from each night. It happens on this phone. Nothing is sent anywhere."
                ).font(
                    .fig(18, .regular))
                Button(allowed == .denied ? "Allow it in Settings" : "Go through my photos") {
                    if allowed == .denied, let u = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(u)
                    } else {
                        Task { allowed = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
                    }
                }.buttonStyle(InkButton()).padding(.top, 6)
            }.padding(22).padding(.vertical, 10).background { Stock(.envelope) }.padding(.top, 28)
        }
    }
    @ViewBuilder private var people: some View {
        let all = store.known.prefix(12)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("You might know").font(.fig(34)).tracking(-0.9)
                Text("From your friends’ photos. Ask a friend to introduce you.").font(.fig(17, .regular)).foregroundStyle(Color.soft)
                    .padding(.bottom, 10)
                ForEach(all) { k in
                    HStack(spacing: 14) {
                        WhoButton(id: k.id, name: k.name) { FaceStamp(.name(k.name), size: 52) }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(k.name).font(.fig(20)).lineLimit(1)
                            Text("Knows \(k.through.prefix(2).map(\.name).formatted(.list(type: .and)))").font(.fig(15, .regular))
                                .foregroundStyle(Color.soft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        if let f = k.through.first {
                            Button("Ask \(f.name)") {
                                // Written for you, and sent only if you send it.
                                router.write = "can you introduce me to \(k.name)? my link: \(Invite.link(store).absoluteString)";
                                router.go(.chat(f.id))
                            }.font(.fig(15)).lineLimit(1).buttonStyle(.glass)
                        }
                    }.padding(.vertical, 6)
                }
            }.padding(.horizontal, 22).padding(.top, 40)
        }
    }
    @ViewBuilder private var found: some View {
        let who = store.friends.filter { $0.fits(find) }, all = store.search(find, labels: eye.labels), w = (screen.size.width - 6) / 3
        ForEach(who.prefix(4)) { f in
            WhoButton(id: f.id, name: f.name) {
                HStack(spacing: 14) {
                    FaceStamp(friend: f, size: 52); Text(f.name).font(.fig(22)); Spacer();
                    Image(systemName: "chevron.right").foregroundStyle(Color.soft)
                }.padding(.horizontal, 22).padding(.vertical, 6)
            }
        }
        if !all.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 3), count: 3), spacing: 3) {
                ForEach(all) { p in
                    Button {
                        router.go(.pap(p))
                    } label: {
                        Photo(print: p.pic.print()).frame(width: w, height: w * 1.25)
                    }.buttonStyle(Dips()).zoomFrom("pap-" + p.id.uuidString).accessibilityLabel(p.text ?? p.who)
                }
            }.padding(.top, 16)
        } else if who.isEmpty {
            Text("Nothing like that. Try a name, a place or a thing.").font(.pen(34)).foregroundStyle(Color.soft).padding(22)
        }
    }
}

/// A night you and your friends were at, from everybody's photos, in the order it happened.
struct EveningCard: View {
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    let night: Evening
    var body: some View {
        let n = night.people.count, some = night.people.prefix(3)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                Text(night.title()).font(.fig(46)).tracking(-1.9).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 12)
                HStack(spacing: -12) {
                    ForEach(Array(some.enumerated()), id: \.element) { i, p in
                        FaceStamp(.name(p), size: 40).rotationEffect(.degrees([-5, 4, -2][i])).zIndex(Double(3 - i))
                    }
                }
            }.padding(.horizontal, 22)
            Text(
                (night.mine ? "You, " : "") + (n > 4 ? Array(some) + ["\(n - 3) more"] : night.people).formatted(.list(type: .and))
            ).font(.fig(18, .regular)).foregroundStyle(Color.soft).lineLimit(2).padding(.horizontal, 22).padding(.top, 2)
            Sideways {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(night.paps.enumerated()), id: \.element.id) { i, p in
                        Button {
                            router.go(.pap(p))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Photo(print: p.pic.print()).frame(width: 164, height: 206)
                                Text(p.date.clock).font(.pen(27)).foregroundStyle(Color.ink).padding(.leading, 3)
                            }.padding([.horizontal, .top], 8).padding(.bottom, 4).background {
                                Stock(.card).shadow(color: .ink.opacity(0.26), radius: 7, y: 5)
                            }.rotationEffect(.degrees([-1.8, 1.4, -0.8, 2][i % 4])).offset(y: i % 2 == 0 ? 0 : 10)
                        }.buttonStyle(Dips()).zoomFrom("pap-" + p.id.uuidString).floatIn(Double(min(i, 3)) * 0.06, x: 60, y: 0, turn: 3)
                            .accessibilityLabel("\(store.isMine(p) ? "You" : p.who), \(p.date.clock)")
                    }
                    Button {
                        router.home(.make)
                    } label: {
                        VStack(spacing: 8) {
                            Slot(width: 130, height: 206); Text("Add yours").font(.fig(16)).foregroundStyle(Color.ink)
                        }
                    }.buttonStyle(Pop()).padding(.top, 8).padding(.leading, 4)
                }.padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 26)
            }.scrollIndicators(.hidden)
        }.padding(.top, 28)
    }
}
/// One night, with the photos it picked. Take any out, then post the rest.
struct NightCard: View {
    @Environment(Router.self) private var router
    @Environment(\.screen) private var screen
    let night: Eye.Night
    var note: String?
    @State private var out: Set<String> = []
    @State private var busy = false
    @State private var trouble: String?
    var body: some View {
        let on = night.picks.filter { !out.contains($0) }
        VStack(alignment: .leading, spacing: 0) {
            Text(night.title).font(.fig(46)).tracking(-1.9).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 22)
            Text(note ?? "\(night.count) photos. These are the ones.").font(.fig(18, .regular)).foregroundStyle(Color.soft).padding(
                .horizontal, 22
            ).padding(.top, 2)
            Sideways {
                HStack(spacing: 14) {
                    ForEach(Array(night.picks.enumerated()), id: \.element) { i, id in
                        let gone = out.contains(id)
                        Button {
                            withAnimation(.settle) { if gone { out.remove(id) } else { out.insert(id) } }
                        } label: {
                            Kept(id: id).frame(width: 148, height: 190).clipped().padding([.horizontal, .top], 8).padding(.bottom, 24)
                                .background { Stock(.card) }.overlay(alignment: .bottomTrailing) {
                                    Image(systemName: gone ? "circle" : "checkmark.circle.fill").font(.system(size: 21)).foregroundStyle(
                                        gone ? Color.soft : .flashRed
                                    ).padding(5)
                                }.shadow(color: .ink.opacity(0.26), radius: 7, y: 5).opacity(gone ? 0.45 : 1).rotationEffect(
                                    .degrees(i % 2 == 0 ? -1.6 : 1.5))
                        }.buttonStyle(Dips()).accessibilityLabel(gone ? "Left out" : "Chosen").accessibilityAddTraits(
                            gone ? [] : .isSelected)
                    }
                }.padding(.horizontal, 22).padding(.vertical, 18)
            }.scrollIndicators(.hidden)
            Button {
                post(on)
            } label: {
                ZStack {
                    Text(on.count == 1 ? "Post this one" : "Post these \(on.count)").opacity(busy ? 0 : 1);
                    if busy { ProgressView().tint(.white) }
                }
            }.buttonStyle(InkButton()).disabled(on.isEmpty || busy).padding(.horizontal, 22)
            if let trouble { Text(trouble).font(.fig(16)).foregroundStyle(Color.pencil).padding(.horizontal, 22).padding(.top, 10) }
        }.padding(.bottom, 40)
    }
    private func post(_ ids: [String]) {
        busy = true
        Task { @MainActor in
            defer { busy = false }; var all: [Pick] = [], lost = 0, made = 0
            for id in ids {
                guard let d = await Gallery.data(id) else { lost += 1; continue }; if PostScreen.isMade(d) { made += 1; continue }
                guard let u = await Task.detached(operation: { UIImage(data: d).flatMap { Negative.save($0)?.0 } }).value
                else { continue }
                all.append(Pick(id: id, image: u, taken: false, faces: await Task.detached { PostScreen.faces(u) }.value))
            }
            trouble =
                made > 0
                ? "Photos made by AI were left out."
                : lost > 0 ? "\(lost == 1 ? "One photo" : "\(lost) photos") didn’t open. Try again when you have a signal." : nil
            if all.isEmpty { Feel.play(.no) } else { router.home(.make); router.picks = all; router.go(.compose) }
        }
    }
    private struct Kept: View {
        let id: String
        @State private var image: UIImage?
        var body: some View {
            Color.ink.opacity(0.08).overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }.task {
                guard image == nil, let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return }
                let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat
                image = await withCheckedContinuation { c in
                    PHImageManager.default().requestImage(
                        for: a, targetSize: CGSize(width: 460, height: 590), contentMode: .aspectFill, options: o
                    ) { u, _ in c.resume(returning: u) }
                }
            }
        }
    }
}
/// The photos with both of you in them, on a friend's profile.
struct Together: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let friend: Friend
    var body: some View {
        let all = store.together(friend)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("You two").font(.fig(32)).tracking(-0.7).padding(.horizontal, 22)
                Text(
                    all.count == 1
                        ? "One photo so far, \(all[0].date.spoken)." : "\(all.count) photos. The first was \(all.last!.date.spoken)."
                ).font(.fig(17, .regular)).foregroundStyle(
                    Color.soft
                ).padding(.horizontal, 22).padding(.top, 2)
                Sideways {
                    HStack(spacing: 14) {
                        ForEach(Array(all.prefix(20).enumerated()), id: \.element.id) { i, p in
                            Button {
                                router.go(.pap(p))
                            } label: {
                                Photo(print: p.pic.print()).frame(width: 128, height: 160).padding([.horizontal, .top], 7).padding(
                                    .bottom, 22
                                ).background { Stock(.card).shadow(color: .ink.opacity(0.24), radius: 6, y: 4) }.rotationEffect(
                                    .degrees(i % 2 == 0 ? -1.5 : 1.6))
                            }.buttonStyle(Dips()).accessibilityLabel(p.date.spoken)
                        }
                    }.padding(.horizontal, 22).padding(.vertical, 16)
                }.scrollIndicators(.hidden)
            }.padding(.top, 40)
        }
    }
}
