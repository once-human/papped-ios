import SwiftUI
import UIKit

/// A few recent photos of friends, left where the widget can reach them.
///
/// The widget can't open the app's own files, so the app copies small versions to a folder they share. Nothing else goes there.
struct WidgetShelf {
    struct Item: Codable, Hashable, Identifiable { var id: UUID; var who: String; var by: String; var date: Date; var x = 0.5; var y = 0.4 }
    static let group = "group.com.papped.circle.prototype", most = 6
    let dir: URL
    init?() {
        guard let d = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.group) else { return nil }
        self.init(dir: d.appending(path: "tray"))
    }
    init(dir: URL) { self.dir = dir }

    private var list: URL { dir.appending(path: "tray.json") }
    private func file(_ id: UUID) -> URL { dir.appending(path: id.uuidString + ".jpg") }
    var items: [Item] { (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? [] }
    func image(_ i: Item) -> UIImage? { UIImage(contentsOfFile: file(i.id).path) }

    /// Returns false when nothing changed, so the widget isn't redrawn for no reason.
    @discardableResult func put(_ new: [Item], image: (Item) -> UIImage?) -> Bool {
        let new = Array(new.prefix(Self.most)), old = items; guard new != old else { return false }
        let fm = FileManager.default; try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var kept: [Item] = []
        for i in new {
            if fm.fileExists(atPath: file(i.id).path) { kept.append(i); continue }
            guard let u = image(i) else { continue }
            let k = min(1, 800 / max(u.size.width, u.size.height))
            let small = u.preparingThumbnail(of: CGSize(width: u.size.width * k, height: u.size.height * k)) ?? u
            if (try? small.jpegData(compressionQuality: 0.8)?.write(to: file(i.id), options: .atomic)) != nil { kept.append(i) }
        }
        for i in old where !kept.contains(where: { $0.id == i.id }) { try? fm.removeItem(at: file(i.id)) }
        try? JSONEncoder().encode(kept).write(to: list, options: .atomic); return true
    }
}
