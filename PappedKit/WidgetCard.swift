import SwiftUI

/// What the Home Screen widget looks like. A friend, and who caught them.
struct WidgetCard: View {
    enum Size { case small, wide, large }
    var item: WidgetShelf.Item?
    var image: UIImage?
    let size: Size
    var body: some View {
        if let item, let image {
            switch size {
            case .small:
                photo(image, item).overlay(alignment: .bottomLeading) {
                    Text(item.who).font(.pen(34)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Color.card).padding(.horizontal, 14)
                        .padding(.bottom, 8).padding(.top, 40).frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                }
            case .wide:
                HStack(spacing: 0) {
                    photo(image, item).aspectRatio(0.95, contentMode: .fit)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Papped").font(.fig(17, .semibold)).tracking(-0.7)
                        Spacer(minLength: 0)
                        Text(item.who).font(.fig(34)).tracking(-1.4).lineLimit(1).minimumScaleFactor(0.5)
                        Text(item.by.isEmpty ? "posted this" : "caught by \(item.by)").font(.pen(25)).lineLimit(1).minimumScaleFactor(0.6)
                    }.foregroundStyle(Color.card).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            case .large:
                VStack(alignment: .leading, spacing: 0) {
                    photo(image, item)
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.who).font(.pen(42)); Spacer(minLength: 8)
                        Text(item.by.isEmpty ? "posted this" : "caught by \(item.by)").font(.fig(14, .regular)).opacity(0.75)
                    }.lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Color.ink).padding(.horizontal, 6).frame(height: 56)
                }.padding([.horizontal, .top], 11).background(Color.card).padding(16)
            }
        } else {
            VStack(alignment: .leading) {
                Text("Papped").font(.fig(size == .small ? 27 : 44, .semibold)).tracking(-1.6)
                Spacer(minLength: 0)
                Text("Your friends turn up here when somebody catches them.").font(.pen(size == .small ? 22 : 30)).minimumScaleFactor(0.7)
            }.foregroundStyle(Color.card).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
    private func photo(_ u: UIImage, _ i: WidgetShelf.Item) -> some View {
        GeometryReader { g in
            let k = max(g.size.width / u.size.width, g.size.height / u.size.height), w = u.size.width * k, h = u.size.height * k
            Image(uiImage: u).resizable().frame(width: w, height: h).offset(x: (g.size.width - w) * i.x, y: (g.size.height - h) * i.y)
        }.clipped()
    }
}

/// Red paper, under everything.
struct WidgetPaper: View {
    var body: some View {
        Color.flashRed.overlay {
            if let u = UIImage(named: "sheet.jpg") { Image(uiImage: u).resizable().scaledToFill().blendMode(.hardLight).opacity(0.6) }
        }.clipped()
    }
}
