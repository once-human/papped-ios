import Photos
import SwiftUI
import Vision

/// Looks at your photos so you don't have to go through them: which are sharp, who has their eyes open, which are the same shot six times.
/// It runs on the phone, only on the last few weeks, and only remembers numbers.
@MainActor @Observable final class Eye {
    struct Night: Identifiable { let id: String, title: String, count: Int, date: Date; var picks: [String] }
    private(set) var nights: [Night] = []
    private(set) var then: Night?
    private(set) var busy = false
    /// What's in each photo in the feed: "beach", "food", "dog".
    private(set) var labels: [String: [String]] = [:]
    @ObservationIgnored private var seen: [String: Judge.Look] = [:]
    @ObservationIgnored private var read = false
    private struct Kept: Codable { var labels: [String: [String]] }
    private let file = URL.cachesDirectory.appending(path: "eye.json")

    func look() async {
        guard !busy else { return }; let s = PHPhotoLibrary.authorizationStatus(for: .readWrite);
        guard s == .authorized || s == .limited, !Camera.isTest || Camera.testScreen == "eye-now" else { return }
        busy = true; defer { busy = false }
        let out = Judge.outings(Self.fetch(from: .now.addingTimeInterval(-24 * 86400), to: .now)).filter { $0.count >= 5 }.prefix(4)
        var made: [Night] = []
        for o in out { if let n = await night(o, Self.title(o)) { made.append(n); withAnimation(.settle) { nights = made } } }
        nights = made
        // The same few days, one, two or three years ago.
        for y in 1...4 {
            guard let d = Calendar.current.date(byAdding: .year, value: -y, to: .now) else { continue }
            let o = Self.fetch(from: d.addingTimeInterval(-2 * 86400), to: d.addingTimeInterval(2 * 86400));
            guard o.count > 2 else { continue }
            if let n = await night(o, y == 1 ? "A year ago" : "\(y) years ago") { withAnimation(.settle) { then = n }; break }
        }
    }
    private func night(_ o: [(id: String, date: Date)], _ title: String) async -> Night? {
        // Bursts of hundreds are thinned first: every photo of a quiet hour, some of a busy one.
        let step = max(1, o.count / 90), some = stride(from: 0, to: o.count, by: step).map { o[$0] }
        let new = some.filter { seen[$0.id] == nil }
        if !new.isEmpty { for l in await Self.judge(new) { seen[l.id] = l } }
        let best = Judge.best(some.compactMap { seen[$0.id] }, most: 8); guard best.count > 1, let d = o.last?.date else { return nil }
        return Night(id: title + (o.first?.id ?? ""), title: title, count: o.count, date: d, picks: best.map(\.id))
    }
    private static func title(_ o: [(id: String, date: Date)]) -> String {
        guard let a = o.first?.date else { return "" };
        let c = Calendar.current, h = c.component(.hour, from: a), dark = h >= 17 || h < 4,
            day = h < 4 ? a.addingTimeInterval(-5 * 3600) : a
        if c.isDateInToday(day) { return dark ? "Tonight" : "Today" }
        if c.isDateInYesterday(day) { return dark ? "Last night" : "Yesterday" }
        let w =
            day > .now.addingTimeInterval(-6 * 86400)
            ? day.formatted(.dateTime.weekday(.wide)) : day.formatted(.dateTime.day().month(.wide))
        return dark ? w + " night" : w
    }
    private static func fetch(from: Date, to: Date) -> [(id: String, date: Date)] {
        let o = PHFetchOptions();
        o.predicate = NSPredicate(
            format: "mediaType == %d AND NOT ((mediaSubtypes & %d) != 0) AND creationDate > %@ AND creationDate < %@",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaSubtype.photoScreenshot.rawValue, from as NSDate, to as NSDate)
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]; var out: [(id: String, date: Date)] = []
        PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in if let d = a.creationDate { out.append((a.localIdentifier, d)) } };
        return out
    }
    nonisolated private static func judge(_ o: [(id: String, date: Date)]) async -> [Judge.Look] {
        await withTaskGroup(of: Judge.Look?.self) { g in
            var out: [Judge.Look] = [], next = 0
            func add() {
                guard next < o.count else { return }; let x = o[next]; next += 1;
                g.addTask(priority: .utility) { await small(x.id).flatMap { judge($0, x.id, x.date) } }
            }
            for _ in 0..<3 { add() }
            for await l in g { if let l { out.append(l) }; add() }
            return out
        }
    }
    /// A small copy that's already on the phone. Nothing is fetched from iCloud for this.
    nonisolated private static func small(_ id: String) async -> CGImage? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions(); o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
        return await withCheckedContinuation { c in
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 640, height: 640), contentMode: .aspectFit, options: o)
            { u, _ in c.resume(returning: u?.cgImage) }
        }
    }
    /// How good one photo is: Apple's own sense of a nice picture, and whether the faces in it came out.
    nonisolated static func judge(_ g: CGImage, _ id: String, _ d: Date) -> Judge.Look? {
        let nice = VNCalculateImageAestheticsScoresRequest(), face = VNDetectFaceCaptureQualityRequest(),
            like = VNGenerateImageFeaturePrintRequest(), hand = VNImageRequestHandler(cgImage: g)
        for r in [nice, face, like] as [VNRequest] { try? hand.perform([r]) }
        var l = Judge.Look(
            id: id, date: d, good: Double(nice.results?.first?.overallScore ?? 0), print: [], useful: nice.results?.first?.isUtility == true
        )
        let f = (face.results ?? []).filter { $0.boundingBox.width > 0.05 }; l.faces = f.count
        // One person with their eyes shut spoils it, so the worst face counts as much as the average.
        let q = f.compactMap { $0.faceCaptureQuality.map(Double.init) }
        if let worst = q.min() { l.good += 0.35 + 0.6 * ((worst + q.reduce(0, +) / Double(q.count)) / 2 - 0.35) }
        if let p = like.results?.first, p.elementType == .float {
            l.print = p.data.withUnsafeBytes { Array($0.bindMemory(to: Swift.Float.self)) }
        }
        return l
    }

    // MARK: What's in the feed
    func read(_ store: Store) async {
        if !read {
            read = true; if let d = try? Data(contentsOf: file), let k = try? JSONDecoder().decode(Kept.self, from: d) { labels = k.labels }
        }
        var new = 0
        for p in store.feed.prefix(300) where labels[p.key] == nil && !p.key.isEmpty {
            guard let u = p.asset.flatMap({ UIImage(named: $0) }) ?? p.file.flatMap(store.thumb), let g = u.cgImage else { continue }
            labels[p.key] = await Task.detached(priority: .utility) { Self.name(g) }.value; new += 1
        }
        if new > 0, let d = try? JSONEncoder().encode(Kept(labels: labels)) { try? d.write(to: file, options: .atomic) }
    }
    nonisolated static func name(_ g: CGImage) -> [String] {
        let r = VNClassifyImageRequest(); try? VNImageRequestHandler(cgImage: g).perform([r])
        return (r.results ?? []).filter { $0.confidence > 0.22 }.prefix(14).map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
    }
}
