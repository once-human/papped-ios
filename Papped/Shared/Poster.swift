import SwiftUI

/// Pictures made to leave the app. Each one is a reason for somebody else to ask what Papped is.
enum Darkcloth {
    /// Draws a view, paper and all, at three times its size.
    @MainActor static func image<V: View>(_ v: V, store: Store, screen: Screen) -> Image? {
        let r = ImageRenderer(
            content: v.overlay { Paper() }.environment(store).environment(\.screen, screen).environment(\.still, true).environment(
                \.colorScheme, .light))
        r.scale = 3; r.isOpaque = true
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// "Still at large." For the friend who always gets away.
struct Wanted: View {
    let name: String
    let by: String
    let times: Int
    /// Your latest photo of them, once there is one.
    var photo: Print?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(times == 0 ? "Still at\nlarge." : times == 1 ? "Got\nthem." : "Got them\nagain.").font(.fig(68)).tracking(-3.6)
                .lineSpacing(-13).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true).foregroundStyle(
                    Color.flashRed)
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [Color(red: 0.24, green: 0.15, blue: 0.09), Color(red: 0.11, green: 0.07, blue: 0.045)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                if let photo {
                    Photo(print: photo)
                } else {
                    GreaseRing(on: true, width: 6).frame(width: 150, height: 170).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Text("no photo yet").font(.pen(28)).foregroundStyle(Color.envelope).padding(14).opacity(photo == nil ? 1 : 0)
            }.frame(height: 218).padding(10).padding(.bottom, 54).background(Color.card).overlay(alignment: .bottomLeading) {
                Text(name).font(.pen(52)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 18).padding(.bottom, 4)
            }
            .shadow(color: .ink.opacity(0.3), radius: 10, y: 6).rotationEffect(.degrees(-1.6)).padding(.top, 18)
            Text(times == 0 ? "Last seen avoiding \(by)'s camera." : "Caught \(times == 1 ? "once" : "\(times) times") by \(by).").font(
                .fig(23)
            ).tracking(-0.4).padding(.top, 22)
            Text(times == 0 ? "If found, hold still." : "They had it coming.").font(.pen(33)).foregroundStyle(Color.pencil).padding(.top, 2)
            Spacer(minLength: 0)
            Text("Papped").font(.fig(26, .semibold)).tracking(-1.2)
        }.foregroundStyle(Color.ink).padding(26).frame(width: 360, height: 640, alignment: .topLeading).background(Color.paper)
    }
}

struct WantedSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @Environment(\.dismiss) private var dismiss
    let name: String
    var catchThem: () -> Void
    @State private var share: Image?
    var body: some View {
        let poster = Wanted(name: name, by: store.data.name, times: store.times(name), photo: store.shots(of: name).first.map(store.print))
        VStack(spacing: 22) {
            poster.overlay { Paper() }.compositingGroup().scaleEffect(0.8).frame(width: 288, height: 512).shadow(
                color: .black.opacity(0.3), radius: 18, y: 10
            ).expose()
            HStack(spacing: 10) {
                if let share {
                    ShareLink(item: share, preview: SharePreview("\(name), still at large", image: share)) {
                        Text("Send the poster").font(.fig(17)).frame(maxWidth: .infinity, minHeight: 40)
                    }.buttonStyle(.glass).tint(.ink)
                }
                Button {
                    dismiss(); catchThem()
                } label: {
                    Text("Catch them").font(.fig(17)).foregroundStyle(Color.card).frame(maxWidth: .infinity, minHeight: 40)
                }.buttonStyle(.glassProminent).tint(.flashRed)
            }
        }.padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 12).frame(maxWidth: .infinity, maxHeight: .infinity).background(
            Color(red: 0.87, green: 0.84, blue: 0.78).ignoresSafeArea()
        )
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .task {
            try? await Task.sleep(for: .milliseconds(400)); share = Darkcloth.image(poster, store: store, screen: screen)
        }
    }
}
