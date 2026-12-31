import SwiftUI

/// Filming your moving picture. Nothing is asked of you: line yourself up, press the button, and do anything for two seconds.
struct FilmScreen: View {
    /// Set when it's for a moving sticker. Otherwise it becomes your picture.
    var sticker: ((Data, Int) -> Void)?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.screen) private var screen
    @StateObject private var camera = FaceCheck()
    private struct Take { let sheets: (cut: Data, room: Data), count: Int, reel: Reel }
    @State private var take: Take?
    @State private var busy = false
    @State private var trouble: String?
    var body: some View {
        let w = min(screen.size.width - 24, (screen.size.height - screen.top - 270) / 1.25), can = camera.state == .hold && !busy
        ZStack(alignment: .topLeading) {
            Color.film.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    if let take {
                        Color.card; Projector(reel: take.reel).transition(.opacity)
                    } else {
                        Color.black
                        if Camera.isTest {
                            LinearGradient(colors: [Color(white: 0.4), Color(white: 0.15)], startPoint: .top, endPoint: .bottom)
                        } else if camera.state != .denied, camera.state != .missing {
                            LiveFace(session: camera.session).blur(radius: busy ? 22 : 0)
                        }
                        if busy { ProgressView().controlSize(.large).tint(.white) }
                        if camera.count > 0 {
                            Text("\(camera.count)").font(.fig(200)).tracking(-8).foregroundStyle(.white).shadow(
                                color: .black.opacity(0.35), radius: 12
                            ).contentTransition(.numericText(countsDown: true)).animation(.snappy, value: camera.count)
                        }
                    }
                }.frame(width: w, height: w * 1.25).clipShape(.rect(cornerRadius: 30)).padding(.top, 64)
                Text(words).font(.fig(20)).multilineTextAlignment(.center).padding(.horizontal, 30).frame(height: 76)
                if take != nil {
                    HStack(spacing: 12) {
                        Button {
                            withAnimation { take = nil }; camera.start()
                        } label: {
                            Text("Again").font(.fig(18)).frame(maxWidth: .infinity, minHeight: 58).overlay(
                                Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5)
                            ).contentShape(Capsule())
                        }
                        Button {
                            if let t = take {
                                if let sticker {
                                    sticker(t.sheets.cut, t.count)
                                } else {
                                    withAnimation(.settle) { store.setFlip(t.sheets, count: t.count, live: true) }
                                }
                            }; dismiss()
                        } label: {
                            Text("Use it").font(.fig(18)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 58).background(
                                Color.card, in: Capsule())
                        }
                    }.buttonStyle(Dips()).padding(.horizontal, 22).frame(height: 88)
                } else if camera.state == .denied {
                    Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.font(.fig(18))
                        .frame(
                            height: 88)
                } else {
                    Button {
                        trouble = nil; camera.roll()
                    } label: {
                        ZStack {
                            Circle().stroke(.white.opacity(0.35), lineWidth: 5)
                            Circle().trim(from: 0, to: Double(camera.filmed) / Double(Flip.most)).stroke(
                                Color.flashRed, style: .init(lineWidth: 5, lineCap: .round)
                            ).rotationEffect(.degrees(-90))
                            RoundedRectangle(cornerRadius: camera.state == .film ? 9 : 34).fill(Color.flashRed).padding(
                                camera.state == .film ? 26 : 9)
                        }.frame(width: 84, height: 84).contentShape(Circle()).animation(.snappy, value: camera.state)
                    }.buttonStyle(Pop()).disabled(!can).opacity(can || camera.state == .film ? 1 : 0.4).frame(height: 88)
                        .accessibilityLabel("Film")
                }
                Spacer(minLength: 0)
            }.foregroundStyle(.white).frame(maxWidth: .infinity)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark").frame(minWidth: 28, minHeight: 28)
            }.buttonStyle(.glass).padding(.horizontal, 16).padding(.top, 6).accessibilityLabel("Close")
        }
        .preferredColorScheme(.dark)
        .onAppear {
            camera.filming = true; if !Camera.isTest { camera.start(); UIApplication.shared.isIdleTimerDisabled = true }
        }
        .onDisappear {
            camera.stop(); UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: camera.state) { _, s in if s == .done { develop() } }
        .onChange(of: camera.count) { _, n in if n > 0 { Feel.count(n) } }.feel(camera.state == .film && camera.count == 0, on: .shutter)
        .feel(.done, take != nil)
    }
    private var words: String {
        if take != nil { return "That’s how it plays." }
        if busy { return "Cutting you out" }
        if let t = trouble ?? camera.hint { return t }
        return switch camera.state {
        case .denied: "Papped needs the camera for this."
        case .missing: "This iPhone can’t film one. Use a photo instead."
        case .film: camera.count > 0 ? "Get ready" : "Do anything"
        case .hold: "Two seconds. Laugh, turn, hide, whatever."
        default: "Get your whole head in"
        }
    }
    private func develop() {
        guard !busy else { return }; busy = true;
        let f = camera.frames, faces = [camera.portrait?.cgImage, f.first, f.last].compactMap { $0 }
        Task { @MainActor in
            defer { busy = false }
            // Your picture has to be you. This is the quiet half of the face check: nothing to do, unless it's somebody else.
            if sticker == nil, store.data.portrait != nil {
                var me: Bool?; for g in faces { let r = await store.isMe(g); if r == true { me = true; break }; me = me ?? r }
                if me != true {
                    trouble = me == nil ? "We couldn’t see your face. Try with more light." : "That doesn’t look like you."; camera.start();
                    return
                }
            }
            let t = await Task.detached(priority: .userInitiated) { () -> Take? in
                guard let s = Scissors.cut(f), let g = Flip.sheet(s.cut, count: min(f.count, Flip.most), scale: 1) else { return nil }
                return Take(sheets: s, count: min(f.count, Flip.most), reel: Reel(Grain.on(g) ?? g, count: min(f.count, Flip.most)))
            }.value
            if t == nil { trouble = "We couldn’t cut you out of that. Try with more light."; camera.start() }
            withAnimation(.easeInOut) { take = t }
        }
    }
}
