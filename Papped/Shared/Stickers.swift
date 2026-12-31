import PencilKit
import PhotosUI
import SwiftUI

/// Your stickers, and the way to make more. Tapping one uses it, wherever this is.
struct StickerDrawer: View {
    @Environment(Store.self) private var store
    /// What tapping does. Without this, it offers everything you can do with it.
    var pick: ((Flip) -> Void)?
    @State private var making = false
    @State private var held: Flip?
    @State private var sending: Flip?
    @State private var losing: Flip?
    private let grid = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    var body: some View {
        ScrollView {
            LazyVGrid(columns: grid, spacing: 18) {
                Button {
                    making = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "scissors").font(.system(size: 24, weight: .medium)); Text("Make one").font(.fig(14))
                    }.foregroundStyle(Color.ink).frame(width: 96, height: 116).overlay(
                        RoundedRectangle(cornerRadius: 16).stroke(Color.ink.opacity(0.7), style: .init(lineWidth: 1.8, dash: [6, 5]))
                    ).contentShape(Rectangle())
                }.buttonStyle(Pop())
                ForEach(faces, id: \.self) { f in cell(f, "Your face") }
                ForEach(store.stickers, id: \.self) { f in cell(f, "Your sticker") }
            }.padding(.horizontal, 20).padding(.vertical, 10)
            if store.stickers.isEmpty {
                Text("Your dog. Your shoes. Kabir’s face when he lost.").font(.pen(28)).foregroundStyle(Color.soft).padding(.horizontal, 22)
                    .padding(.top, 6)
                    .frame(
                        maxWidth: .infinity, alignment: .leading)
            }
        }.scrollIndicators(.hidden).foregroundStyle(Color.ink).fullScreenCover(isPresented: $making) {
            StickerMaker { f in if let pick { pick(f) } }
        }
        .confirmationDialog("", isPresented: Binding(get: { held != nil }, set: { if !$0 { held = nil } }), presenting: held) { f in
            Button("Send to a friend") { sending = f }
            if f.sticker == true { Button("Delete", role: .destructive) { losing = f } }
        }
        .alert("Delete this sticker?", isPresented: Binding(get: { losing != nil }, set: { if !$0 { losing = nil } }), presenting: losing) {
            f in
            Button("Delete it", role: .destructive) {
                Feel.play(.tear); withAnimation(.settle) { store.peel(f) }
            }
            Button("Keep it", role: .cancel) {}
        } message: { _ in
            Text("It stays on anything you already stuck it to.")
        }
        .sheet(item: $sending) { f in SendSheet { store.send(f, to: $0.id) } }.feel(
            .stick, store.stickers.count
        )
        #if DEBUG
            .task { if Camera.isTest, Camera.testScreen == "maker" { try? await Task.sleep(for: .milliseconds(300)); making = true } }
        #endif
    }
    private var faces: [Flip] { [store.data.flip].compactMap { $0 } + (store.data.flips ?? []) }
    private func cell(_ f: Flip, _ t: String) -> some View {
        Button {
            if let pick { pick(f) } else { held = f }
        } label: {
            FaceStamp(.flip(f), size: 100)
        }.buttonStyle(Pop()).accessibilityLabel(t).contextMenu {
            Button("Send to a friend", systemImage: "paperplane") { sending = f }
            if f.sticker == true { Button("Delete", systemImage: "trash", role: .destructive) { losing = f } }
        }
    }
}
extension Flip: Identifiable { var id: UUID? { file } }

/// One table for making stickers: a photo, a drawing, your words, or yourself moving. Whatever you start with, the shape, the edge and the words can
/// be changed before you keep it.
struct StickerMaker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.screen) private var screen
    /// Told about the one you just made.
    var made: (Flip) -> Void = { _ in }
    @State private var photo: UIImage?
    @State private var cut: CGImage?
    @State private var shape = 0
    @State private var edge: Color? = .card
    @State private var words = ""
    @State private var ink = Ink.red
    @State private var picked: PhotosPickerItem?
    @State private var shooting = false
    @State private var filming = false
    @State private var drawing = false
    @State private var strokes = PKDrawing()
    @State private var busy = false
    @State private var trouble: String?
    @State private var ready: UIImage?
    @FocusState private var typing: Bool
    private var has: Bool { photo != nil || drawing && !strokes.bounds.isEmpty || !words.trimmed.isEmpty }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark").frame(width: 28, height: 28)
                }.buttonStyle(.glass).accessibilityLabel("Close"); Spacer()
                Button("Keep it") { keep() }.font(.fig(17)).buttonStyle(.glassProminent).tint(.flashRed).disabled(!has || busy)
            }.padding(.horizontal, 18).padding(.top, 10)
            table.frame(maxWidth: .infinity, maxHeight: .infinity)
            if let trouble {
                Text(trouble).font(.fig(16)).foregroundStyle(Color.pencil).multilineTextAlignment(.center).padding(.horizontal, 24)
            }
            if photo != nil {
                Picking(options: ["Cut out", "Circle", "Whole photo"], on: $shape).padding(.horizontal, 20)
            }
            if photo != nil || drawing {
                HStack(spacing: 14) {
                    ForEach(
                        Array([nil, Color.card, .ink, .flashRed, .envelope, Ink.blue.color, Ink.pink.color].enumerated()), id: \.offset
                    ) { _, c in
                        Button {
                            withAnimation(.snappy) { edge = c }
                        } label: {
                            Circle().fill(c ?? .clear).overlay { if c == nil { Image(systemName: "circle.slash").font(.system(size: 20)) } }
                                .frame(width: 28, height: 28).shadow(
                                    color: .ink.opacity(0.25), radius: 1.5, y: 1
                                ).overlay { GreaseRing(on: edge == c, width: 3).padding(-6) }.padding(4)
                        }.buttonStyle(Dips()).accessibilityLabel(c == nil ? "No edge" : "Edge colour")
                    }
                }.padding(.horizontal, 22)
            }
            VStack(alignment: .leading, spacing: 8) {
                TextField(photo == nil && !drawing ? "or just write something" : "add words", text: $words, axis: .vertical).font(.pen(34))
                    .foregroundStyle(ink.color).lineLimit(1...2)
                    .focused($typing).onChange(of: words) { _, t in if t.count > 40 { words = String(t.prefix(40)) } }
                if drawing || !words.isEmpty {
                    HStack(spacing: 8) {
                        ForEach([Ink.red, .blue, .pink, .yellow, .black], id: \.self) { c in
                            Button {
                                ink = c
                            } label: {
                                Circle().fill(c.color).frame(width: 24, height: 24).overlay {
                                    GreaseRing(on: ink == c, width: 2.5).padding(-5)
                                }.padding(8).contentShape(Rectangle())
                            }.buttonStyle(Dips()).accessibilityLabel(c.rawValue)
                        }
                    }.padding(.leading, -8)
                }
            }.padding(.horizontal, 22).padding(.vertical, 8).background(Color.ink.opacity(0.06), in: .rect(cornerRadius: 24)).padding(
                .horizontal, 16
            ).animation(.settle, value: words.isEmpty)
            HStack(spacing: 8) {
                PhotosPicker(selection: $picked, matching: .images) { way("Photo", "photo") }.buttonStyle(Pop())
                button("Camera", "camera") { shooting = true }
                button("Draw", "scribble.variable") {
                    withAnimation(.settle) {
                        photo = nil; drawing = true
                    }
                }
                button("Moving", "video") { filming = true }
                if UIPasteboard.general.hasImages {
                    button("Paste", "doc.on.clipboard") { if let u = UIPasteboard.general.image { start(u) } }
                }
            }.padding(.horizontal, 14).padding(.bottom, 14)
        }.foregroundStyle(Color.ink).onPaper().ignoresSafeArea(
            .keyboard, edges: typing ? [] : .bottom
        )
        #if DEBUG
            .task { if Camera.isTest, Camera.testScreen == "maker", let u = UIImage(named: "redcup") { start(u); words = "third cup" } }
        #endif
        .onChange(of: picked) { _, p in
            guard let p else { return }; picked = nil
            Task { @MainActor in
                guard let d = try? await p.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                    trouble = "That one didn’t open."; return
                }
                if PostScreen.isMade(d) { trouble = "That one was made by AI, so it stays out."; return }; start(u)
            }
        }
        .task(id: "\(shape)\(edge.map { "\($0)" } ?? "-")\(cut == nil)\(photo.map { "\(ObjectIdentifier($0))" } ?? "")") { await show() }
        .fullScreenCover(isPresented: $shooting) {
            QuickCamera { u in
                shooting = false; if let u { start(u) }
            }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $filming) {
            FilmScreen { d, n in
                if let f = store.addSticker(d, count: n) { made(f); dismiss() }
            }
        }
    }
    @ViewBuilder private var table: some View {
        let w = min(screen.size.width - 90, 300)
        ZStack {
            if drawing {
                Sketch(drawing: $strokes, colour: UIColor(ink.color)).frame(width: w, height: w * 1.25).background(
                    Color.card, in: .rect(cornerRadius: 18)
                ).shadow(
                    color: .ink.opacity(0.16), radius: 6, y: 3
                ).overlay(alignment: .topTrailing) {
                    if !strokes.bounds.isEmpty {
                        Button {
                            strokes = PKDrawing()
                        } label: {
                            Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
                        }.accessibilityLabel("Start again")
                    }
                }
            } else if let ready {
                Image(uiImage: ready).resizable().scaledToFit().frame(maxWidth: w, maxHeight: w * 1.25).shadow(
                    color: .ink.opacity(0.28), radius: 6, y: 4
                ).transition(
                    .scale(scale: 0.8).combined(with: .opacity))
            } else if photo == nil {
                Text(words.trimmed.isEmpty ? "Anything can\nbe a sticker." : " ").font(.fig(40)).tracking(-1.6).multilineTextAlignment(
                    .center)
            }
            if busy { ProgressView().controlSize(.large) }
            if !words.trimmed.isEmpty {
                Text(words).font(.pen(66)).foregroundStyle(ink.color).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
                    .shadow(color: .card, radius: 0, x: 1.5, y: 1.5).shadow(
                        color: .card, radius: 0, x: -1.5, y: -1.5
                    ).padding(.horizontal, 30).frame(maxHeight: photo == nil && !drawing ? nil : w * 1.25, alignment: .bottom)
                    .allowsHitTesting(false)
            }
        }.animation(.spring(duration: 0.4, bounce: 0.3), value: ready)
    }
    private func way(_ t: String, _ i: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: i).font(.system(size: 20, weight: .medium)).frame(height: 24); Text(t).font(.fig(13))
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 62).background(Color.card, in: .rect(cornerRadius: 16)).shadow(
            color: .ink.opacity(0.14), radius: 2, y: 1)
    }
    private func button(_ t: String, _ i: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { way(t, i) }.buttonStyle(Pop())
    }
    private func start(_ u: UIImage) {
        trouble = nil; drawing = false; cut = nil; ready = nil; photo = u; busy = true
        Task { @MainActor in
            let g = await Task.detached(priority: .userInitiated) { Scissors.lift(u) }.value; busy = false;
            guard photo === u else { return }
            cut = g; if g == nil { shape = 1; trouble = "Nothing in it stood out, so here it is in a circle." } else { shape = 0 }
        }
    }
    /// The picture part, in the shape and with the edge you've chosen.
    private func art() async -> CGImage? {
        let e = edge.map { UIColor($0) }
        if drawing {
            let b = strokes.bounds.insetBy(dx: -8, dy: -8); guard !strokes.bounds.isEmpty else { return nil }
            var i: UIImage?; UITraitCollection(userInterfaceStyle: .light).performAsCurrent { i = strokes.image(from: b, scale: 3) }
            return i?.cgImage.flatMap { Scissors.edge($0, e) }
        }
        guard let photo else { return nil }; let k = shape, c = cut
        return await Task.detached(priority: .userInitiated) {
            (k == 0 ? c : Scissors.shaped(photo, round: k == 1)).flatMap { Scissors.edge($0, e) }
        }.value
    }
    private func show() async {
        guard photo != nil, shape != 0 || cut != nil else { return }; let g = await art();
        if !Task.isCancelled { ready = g.map { UIImage(cgImage: $0) } }
    }
    private func keep() {
        busy = true
        Task { @MainActor in
            defer { busy = false }; let g = await art(), t = words.trimmed
            guard let d = g == nil ? Scissors.written(t, ink.color) : Scissors.finish(g!, t, ink.color),
                let f = withAnimation(.settle, { store.addSticker(d) })
            else {
                trouble = "That didn’t work. Try another one."; return
            }
            made(f); dismiss()
        }
    }
}
/// Paper to draw on with a finger.
private struct Sketch: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    let colour: UIColor
    final class Hand: NSObject, PKCanvasViewDelegate {
        var up: Sketch; init(_ s: Sketch) { up = s }
        func canvasViewDrawingDidChange(_ c: PKCanvasView) {
            let d = c.drawing; DispatchQueue.main.async { if self.up.drawing != d { self.up.drawing = d } }
        }
    }
    func makeCoordinator() -> Hand { Hand(self) }
    func makeUIView(context c: Context) -> PKCanvasView {
        let v = PKCanvasView(); v.drawingPolicy = .anyInput; v.backgroundColor = .clear; v.isOpaque = false; v.isScrollEnabled = false;
        v.overrideUserInterfaceStyle = .light
        v.delegate = c.coordinator; return v
    }
    func updateUIView(_ v: PKCanvasView, context c: Context) {
        c.coordinator.up = self; v.tool = PKInkingTool(.marker, color: colour, width: 14);
        if drawing.strokes.isEmpty, !v.drawing.strokes.isEmpty { v.drawing = drawing }
    }
}
/// The drawer as a page of its own, from your profile.
struct StickerScreen: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 18) {
                Text("Stickers").font(.fig(60)).tracking(-3).foregroundStyle(Color.ink).padding(.horizontal, 20)
                StickerDrawer()
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).onPaper()
        } glass: {
            EmptyView()
        }
    }
}
