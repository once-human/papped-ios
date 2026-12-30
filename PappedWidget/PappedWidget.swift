import SwiftUI
import WidgetKit

@main struct PappedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "friends", provider: Friends()) { e in
            Card(entry: e).widgetURL(e.item.flatMap { URL(string: "papped://pap/\($0.id.uuidString)") })
        }
        .configurationDisplayName("Friends, caught").description("The latest photos of your friends, taken by their friends.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge]).contentMarginsDisabled()
    }
}

struct Moment: TimelineEntry { var date: Date; var item: WidgetShelf.Item?; var image: UIImage? }

/// The newest photo first, then back through the recent ones, one an hour. The app asks for a fresh start when something arrives.
struct Friends: TimelineProvider {
    private func first() -> Moment {
        let s = WidgetShelf(), i = s?.items.first; return Moment(date: .now, item: i, image: i.flatMap { s?.image($0) })
    }
    func placeholder(in c: Context) -> Moment { Moment(date: .now) }
    func getSnapshot(in c: Context, completion: @escaping (Moment) -> Void) { completion(first()) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        guard let s = WidgetShelf(), !s.items.isEmpty else { completion(Timeline(entries: [first()], policy: .never)); return }
        let e = s.items.enumerated().map { n, i in Moment(date: .now.addingTimeInterval(Double(n) * 3600), item: i, image: s.image(i)) }
        completion(Timeline(entries: e, policy: .atEnd))
    }
}

struct Card: View {
    @Environment(\.widgetFamily) private var family
    let entry: Moment
    var body: some View {
        WidgetCard(item: entry.item, image: entry.image, size: family == .systemSmall ? .small : family == .systemMedium ? .wide : .large)
            .containerBackground(for: .widget) { WidgetPaper() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.item.map { "\($0.who), caught by \($0.by)" } ?? "Papped. No photos yet.")
    }
}
