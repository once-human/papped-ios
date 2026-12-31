import Photos
import PhotosUI
import SwiftUI

/// Your whole gallery, shown inside Papped, if you allow it. Looking never copies anything. Only photos you pick are opened.
@Observable final class Gallery: NSObject, PHPhotoLibraryChangeObserver {
    struct Album: Identifiable { let id: String; let name: String; let photos: PHFetchResult<PHAsset> }
    private(set) var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var albums: [Album] = []
    var album = "recent"
    @ObservationIgnored private var watching = false
    @ObservationIgnored let maker = PHCachingImageManager()
    var open: Bool { status == .authorized || status == .limited }
    var shown: PHFetchResult<PHAsset>? { (albums.first { $0.id == album } ?? albums.first)?.photos }

    func ask() async { status = await PHPhotoLibrary.requestAuthorization(for: .readWrite); load() }
    func load() {
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite); guard open else { return }
        if !watching { PHPhotoLibrary.shared().register(self); watching = true }
        func rules(_ more: String? = nil, _ a: [Any] = []) -> PHFetchOptions {
            let o = PHFetchOptions(); o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let shots = PHAssetMediaSubtype.photoScreenshot.rawValue
            o.predicate = NSPredicate(
                format: "mediaType == %d AND NOT ((mediaSubtypes & %d) != 0)" + (more.map { " AND " + $0 } ?? ""),
                argumentArray: [PHAssetMediaType.image.rawValue, shots] + a)
            return o
        }
        let week = Date.now.addingTimeInterval(-7 * 86400)
        var out = [
            Album(id: "recent", name: "Everything", photos: PHAsset.fetchAssets(with: rules())),
            Album(id: "week", name: "This week", photos: PHAsset.fetchAssets(with: rules("creationDate > %@", [week]))),
        ]
        for (k, n) in [(PHAssetCollectionSubtype.smartAlbumFavorites, "Favourites"), (.smartAlbumSelfPortraits, "Selfies")] {
            if let c = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: k, options: nil).firstObject {
                out.append(Album(id: c.localIdentifier, name: n, photos: PHAsset.fetchAssets(in: c, options: rules())))
            }
        }
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { c, _, stop in
            out.append(
                Album(id: c.localIdentifier, name: c.localizedTitle ?? "Album", photos: PHAsset.fetchAssets(in: c, options: rules())))
            if out.count > 40 { stop.pointee = true }
        }
        albums = out.filter { $0.id == "recent" || $0.photos.count > 0 }
        if !albums.contains(where: { $0.id == album }) { album = "recent" }
    }
    func photoLibraryDidChange(_ c: PHChange) { DispatchQueue.main.async { self.load() } }
    /// The whole photo, fetched from iCloud if that's where it is.
    static func data(_ id: String) async -> Data? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat; o.version = .current
        return await withCheckedContinuation { c in
            PHImageManager.default().requestImageDataAndOrientation(for: a, options: o) { d, _, _, _ in c.resume(returning: d) }
        }
    }
}

/// Three across, newest first, with your albums along the top.
struct GalleryGrid: View {
    @Environment(\.screen) private var screen
    let gallery: Gallery
    @Binding var chosen: [String]
    let room: Int
    var body: some View {
        let w = (screen.size.width - 4) / 3, all = gallery.shown
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 20) {
                    ForEach(gallery.albums) { a in
                        let on = a.id == gallery.album
                        Button {
                            gallery.album = a.id
                        } label: {
                            Text(a.name).font(.fig(18)).foregroundStyle(on ? Color.ink : .soft).lineLimit(1).padding(.vertical, 12).overlay(
                                alignment: .bottom
                            ) {
                                if on { Capsule().fill(Color.flashRed).frame(height: 3).padding(.bottom, 5) }
                            }
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    if gallery.status == .limited { Button("Choose more") { more() }.font(.fig(18)).foregroundStyle(Color.pencil) }
                }.padding(.horizontal, 20)
            }.scrollIndicators(.hidden)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 2), count: 3), spacing: 2) {
                    ForEach(0..<(all?.count ?? 0), id: \.self) { i in
                        if let a = all?.object(at: i) { cell(a, w) }
                    }
                }
                if all?.count == 0 { Text("Nothing here yet.").font(.pen(34)).foregroundStyle(Color.soft).padding(.top, 60) }
                Color.clear.frame(height: 150)
            }.id(gallery.album)
        }
    }
    private func cell(_ a: PHAsset, _ w: CGFloat) -> some View {
        let n = chosen.firstIndex(of: a.localIdentifier)
        return Button {
            withAnimation(.settle) {
                if let n { chosen.remove(at: n) } else if chosen.count < room { chosen.append(a.localIdentifier) }
            }
        } label: {
            Thumb(asset: a, maker: gallery.maker, side: w).overlay {
                if let n {
                    Color.black.opacity(0.25); GreaseRing(on: true, width: 5).padding(12)
                    Text("\(n + 1)").font(.pen(52)).foregroundStyle(.white)
                }
            }.frame(width: w, height: w * 1.2).clipped().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(a.creationDate.map { "Photo, \($0.spoken)" } ?? "Photo").accessibilityAddTraits(
            n != nil ? .isSelected : [])
    }
    private func more() {
        guard let r = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first
        else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: r)
    }
    private struct Thumb: View {
        let asset: PHAsset; let maker: PHCachingImageManager; let side: CGFloat
        @State private var image: UIImage?
        @State private var ask: PHImageRequestID?
        var body: some View {
            ZStack {
                Color.ink.opacity(0.08); if let image { Image(uiImage: image).resizable().scaledToFill() }
            }.frame(width: side, height: side * 1.2).onAppear {
                guard image == nil else { return }; let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true;
                o.deliveryMode = .opportunistic
                ask = maker.requestImage(
                    for: asset, targetSize: CGSize(width: side * 3, height: side * 3.6), contentMode: .aspectFill, options: o
                ) { u, _ in
                    if let u { image = u }
                }
            }.onDisappear { if let ask { maker.cancelImageRequest(ask) } }
        }
    }
}

/// The phone's own camera, for a quick photo in a chat.
struct QuickCamera: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeCoordinator() -> Hand { Hand(done) }
    func makeUIViewController(context c: Context) -> UIImagePickerController {
        let p = UIImagePickerController(); p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = c.coordinator; return p
    }
    func updateUIViewController(_ v: UIImagePickerController, context: Context) {}
    final class Hand: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void; init(_ d: @escaping (UIImage?) -> Void) { done = d }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) {
            done(i[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil) }
    }
}

/// The newest photo on the phone, if Papped is allowed to see it. Otherwise a small stack of nothing in particular.
struct LastPhoto: View {
    @State private var image: UIImage?
    var body: some View {
        LinearGradient(colors: [.envelope, .flashRed], startPoint: .topLeading, endPoint: .bottomTrailing).overlay {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo.on.rectangle").foregroundStyle(.white)
            }
        }.clipped().task {
            let s = PHPhotoLibrary.authorizationStatus(for: .readWrite); guard s == .authorized || s == .limited else { return }
            let f = PHFetchOptions(); f.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]; f.fetchLimit = 1
            guard let a = PHAsset.fetchAssets(with: .image, options: f).firstObject else { return }; let o = PHImageRequestOptions();
            o.deliveryMode = .highQualityFormat
            image = await withCheckedContinuation { c in
                PHImageManager.default().requestImage(
                    for: a, targetSize: CGSize(width: 150, height: 180), contentMode: .aspectFill, options: o
                ) { u, _ in c.resume(returning: u) }
            }
        }
    }
}
