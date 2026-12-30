import PhotosUI
import SwiftUI

/// Where you make stickers and keep them: from a photo, the camera, or your own handwriting.
struct StickerDrawer: View {
    @Environment(Store.self) private var store
    /// Tapping one sends it. Without this, it's only for looking after them.
    var pick: ((Flip) -> Void)?
    @State private var choosing = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var shooting = false
    @State private var writing = false
    @State private var busy = 0
    @State private var trouble: String?
    private let grid = [GridItem(.adaptive(minimum: 78), spacing: 12)]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    make("Photo", "photo") { choosing = true }
                    make("Camera", "camera") { shooting = true }
                    make("Write", "pencil.line") { writing = true }
                }.padding(.horizontal, 14)
            }.scrollIndicators(.hidden)
            if let trouble { Text(trouble).font(.fig(16)).foregroundStyle(Color.pencil).padding(.horizontal, 16) }
            ScrollView {
                LazyVGrid(columns: grid, spacing: 12) {
                    ForEach(0..<busy, id: \.self) { _ in ProgressView().frame(height: 96) }
                    if pick != nil { ForEach(faces, id: \.self) { f in cell(f, "Your face") } }
                    ForEach(store.stickers, id: \.self) { f in
                        cell(f, "Your sticker").contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.settle) { store.peel(f) } }
                        }
                    }
                }.padding(.horizontal, 14).padding(.vertical, 6)
                if store.stickers.isEmpty, busy == 0 {
                    Text("Your dog. Your shoes. Kabir's face when he lost.").font(.pen(28)).foregroundStyle(Color.soft).padding(
                        .horizontal, 16
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }.scrollIndicators(.hidden)
        }.foregroundStyle(Color.ink)
            .photosPicker(isPresented: $choosing, selection: $picked, maxSelectionCount: 20, matching: .images)
            .onChange(of: picked) { _, p in if !p.isEmpty { picked = []; take(p) } }
            .fullScreenCover(isPresented: $shooting) {
                QuickCamera { u in
                    shooting = false; if let u { cut([u]) }
                }.ignoresSafeArea()
            }
            .sheet(isPresented: $writing) { WriteSticker().presentationDetents([.medium, .large]) }
            .sensoryFeedback(.impact(weight: .medium), trigger: store.stickers.count)
    }
    private var faces: [Flip] { [store.data.flip].compactMap { $0 } + (store.data.flips ?? []) }
    @ViewBuilder private func cell(_ f: Flip, _ t: String) -> some View {
        if let pick {
            Button {
                pick(f)
            } label: {
                FaceStamp(.flip(f), size: 78, lively: f.sticker != true)
            }.buttonStyle(Pop()).accessibilityLabel(t)
        } else {
            FaceStamp(.flip(f), size: 78).accessibilityLabel(t)
        }
    }
    private func make(_ t: String, _ i: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Label(t, systemImage: i).font(.fig(16)).foregroundStyle(Color.ink).padding(.horizontal, 15).frame(height: 42).background(
                Color.card, in: Capsule()
            )
            .shadow(color: .ink.opacity(0.14), radius: 2, y: 1)
        }.buttonStyle(Pop())
    }
    private func take(_ p: [PhotosPickerItem]) {
        Task { @MainActor in
            for i in p {
                guard let d = try? await i.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                    trouble = "One of those didn't open."; continue
                }
                if PostScreen.isMade(d) { trouble = "One of those was made by AI, so it stays out."; continue }
                await one(u)
            }
        }
    }
    private func cut(_ u: [UIImage]) { Task { @MainActor in for i in u { await one(i) } } }
    @MainActor private func one(_ u: UIImage) async {
        trouble = nil; busy += 1; let d = await Task.detached(priority: .userInitiated) { Scissors.sticker(u) }.value; busy -= 1
        guard let d else { trouble = "Nothing in that photo stood out enough to cut."; return }
        _ = withAnimation(.settle) { store.addSticker(d) }
    }
}
/// A sticker in your own words.
private struct WriteSticker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var ink = Ink.red
    @FocusState private var on: Bool
    var body: some View {
        VStack(spacing: 22) {
            TextField("write it", text: $text, axis: .vertical).font(.pen(76)).multilineTextAlignment(.center).foregroundStyle(ink.color)
                .lineLimit(1...3).focused($on)
                .padding(.top, 36).onChange(of: text) { _, t in if t.count > 40 { text = String(t.prefix(40)) } }
            HStack(spacing: 16) {
                ForEach([Ink.red, .blue, .pink, .yellow, .black], id: \.self) { c in
                    Button {
                        ink = c
                    } label: {
                        Circle().fill(c.color).frame(width: 34, height: 34).overlay { GreaseRing(on: ink == c, width: 3).padding(-7) }
                            .padding(6)
                    }.buttonStyle(.plain).accessibilityLabel(c.rawValue)
                }
            }
            Button("Make it a sticker") {
                if let d = Scissors.written(text.trimmed, ink.color) { withAnimation(.settle) { _ = store.addSticker(d) } }; dismiss()
            }.buttonStyle(InkButton()).disabled(text.trimmed.isEmpty)
            Spacer(minLength: 0)
        }.padding(.horizontal, 22).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper.ignoresSafeArea()).onAppear {
            on = true
        }
    }
}
/// The drawer as a page of its own, from your profile.
struct StickerScreen: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 18) {
                Text("Stickers").font(.fig(60)).tracking(-3).foregroundStyle(Color.ink).padding(.horizontal, 20)
                StickerDrawer()
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.paper.ignoresSafeArea())
        } glass: {
            EmptyView()
        }
    }
}
