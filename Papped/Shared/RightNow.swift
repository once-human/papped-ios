import PhotosUI
import SwiftUI

/// A small paper note with a tail, for what somebody said.
struct Said: Shape {
    func path(in r: CGRect) -> Path {
        let note = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 7), cornerRadius: 14)
        var p = Path(); p.move(to: CGPoint(x: r.midX - 7, y: r.maxY - 8)); p.addLine(to: CGPoint(x: r.midX - 1, y: r.maxY));
        p.addLine(to: CGPoint(x: r.midX + 7, y: r.maxY - 8)); p.closeSubpath(); return note.union(p)
    }
}
/// "Right now": what you and your friends are up to, in a few words, for a day. Yours is always first.
struct Around: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var writing = false
    @State private var open: Reading?
    private struct Reading: Identifiable { let friend: Friend, now: Now; var id: UUID { now.id } }
    var body: some View {
        let all = store.nows, my = store.myNow
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Right now").font(.fig(32)).tracking(-0.9); Spacer()
                if !store.friends.isEmpty { Text("gone in a day").font(.pen(26)).foregroundStyle(Color.soft) }
            }.foregroundStyle(Color.ink).padding(.horizontal, 22)
            Sideways {
                LazyHStack(alignment: .bottom, spacing: 14) {
                    note(
                        my?.text.isEmpty == false ? my!.text : my != nil ? "a photo" : "What are you up to?", photo: my?.file, name: "You",
                        who: .me, new: false, tilt: -2
                    ) {
                        writing = true
                    }.overlay(alignment: .bottomTrailing) {
                        if my == nil {
                            Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.card).frame(
                                width: 28, height: 28
                            ).background(
                                Color.flashRed, in: Circle()
                            ).overlay(Circle().stroke(Color.paper, lineWidth: 3)).offset(x: -8, y: -22).allowsHitTesting(false)
                        }
                    }
                    ForEach(Array(all.enumerated()), id: \.element.now.id) { i, m in
                        note(
                            m.now.text.isEmpty ? "a photo" : m.now.text, photo: m.now.file, name: m.friend.name, who: .friend(m.friend),
                            new: m.new, tilt: i % 2 == 0 ? 2 : -2
                        ) {
                            open = Reading(friend: m.friend, now: m.now); store.heard(m.now)
                        }
                    }
                    if store.friends.isEmpty {
                        Button {
                            router.adder = .init()
                        } label: {
                            VStack(spacing: 5) {
                                Slot(width: 72, height: 86).padding(.bottom, 1);
                                Text("Add a friend").font(.fig(15)).foregroundStyle(Color.ink)
                                    .frame(height: 19)
                            }.frame(width: 126)
                        }.buttonStyle(Pop())
                    }
                }.padding(.horizontal, 22).padding(.vertical, 10)
            }.scrollIndicators(.hidden).frame(height: 216)
        }.padding(.top, 30).padding(.bottom, 26).sheet(isPresented: $writing) { NowWriter() }
            .sheet(item: $open) { NowReader(friend: $0.friend, now: $0.now) }
            #if DEBUG
                .task {
                    guard Camera.isTest else { return }; try? await Task.sleep(for: .milliseconds(700))
                    if Camera.testScreen == "at-write" { writing = true }
                    if Camera.testScreen == "at-note", let m = all.first(where: { $0.now.file != nil }) {
                        open = Reading(friend: m.friend, now: m.now)
                    }
                }
            #endif
    }
    private func note(_ t: String, photo: UUID?, name: String, who: FaceStamp.Who, new: Bool, tilt: Double, _ go: @escaping () -> Void)
        -> some View
    {
        Button(action: go) {
            VStack(spacing: 5) {
                HStack(spacing: 7) {
                    if let photo {
                        Photo(print: Print(id: photo.uuidString, file: photo)).frame(width: 24, height: 30).clipShape(
                            .rect(cornerRadius: 4))
                    }
                    Text(t).font(.fig(14)).lineHeight(.multiple(factor: 1.12)).lineLimit(3).multilineTextAlignment(
                        photo == nil ? .center : .leading)
                }.foregroundStyle(new ? Color.card : .ink).padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 15).frame(
                    minWidth: 60, maxWidth: 126
                )
                .background { Said().fill(new ? Color.flashRed : .card).shadow(color: .ink.opacity(0.16), radius: 3, y: 2) }.rotationEffect(
                    .degrees(tilt)
                ).fixedSize(horizontal: false, vertical: true)
                FaceStamp(who, size: 84)
                Text(name).font(.fig(15)).foregroundStyle(Color.ink).lineLimit(1).frame(height: 19)
            }.frame(width: 126)
        }.buttonStyle(Pop()).accessibilityElement(children: .ignore).accessibilityLabel("\(name): \(t)").accessibilityAddTraits(.isButton)
    }
}

/// A place for a photo that isn't here yet.
struct Slot: View {
    var width: CGFloat = 92, height: CGFloat = 114, plus = true
    var body: some View {
        RoundedRectangle(cornerRadius: 4).stroke(Color.ink.opacity(0.55), style: .init(lineWidth: 1.6, dash: [6, 5])).frame(
            width: width, height: height
        ).overlay { if plus { Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(Color.ink) } }
            .contentShape(
                Rectangle())
    }
}
/// Writing yours.
struct NowWriter: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var photo: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var shooting = false
    @State private var trouble: String?
    @FocusState private var on: Bool
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button("Cancel") { dismiss() }.font(.fig(17)); Spacer()
                Button("Share") {
                    store.setNow(text, photo: photo); dismiss()
                }.font(.fig(17)).buttonStyle(.glassProminent).tint(.flashRed).disabled(text.trimmed.isEmpty && photo == nil)
            }.padding(.top, 20)
            VStack(spacing: 6) {
                VStack(spacing: 10) {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill().frame(width: 130, height: 150).clipShape(.rect(cornerRadius: 4))
                            .overlay(
                                alignment: .topTrailing
                            ) {
                                Button {
                                    withAnimation { self.photo = nil }
                                } label: {
                                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(
                                        width: 28, height: 28
                                    ).background(
                                        .black.opacity(0.6), in: Circle()
                                    ).padding(6)
                                }.buttonStyle(Dips()).accessibilityLabel("Take the photo off")
                            }
                    }
                    TextField("What are you up to?", text: $text, axis: .vertical).font(.fig(22)).multilineTextAlignment(.center).lineLimit(
                        1...3
                    ).focused($on)
                        .onChange(of: text) { _, t in if t.count > Now.most { text = String(t.prefix(Now.most)) } }
                }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 22).frame(maxWidth: 290).background {
                    Said().fill(Color.card).shadow(color: .ink.opacity(0.18), radius: 5, y: 3)
                }.rotationEffect(.degrees(-2))
                FaceStamp(.me, size: 116)
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $picked, matching: .images) { chip("Photo", "photo") }.buttonStyle(Pop())
                Button {
                    shooting = true
                } label: {
                    chip("Camera", "camera")
                }.buttonStyle(Pop())
                if store.myNow != nil {
                    Button {
                        withAnimation { store.dropNow() }; dismiss()
                    } label: {
                        chip("Take it down", "xmark")
                    }.buttonStyle(Pop())
                }
            }
            if let trouble { Text(trouble).font(.fig(16)).foregroundStyle(Color.pencil).multilineTextAlignment(.center) }
            Text("Your friends see this next to your face for a day. They can reply in your chat.").font(.fig(15, .regular))
                .foregroundStyle(Color.soft)
                .multilineTextAlignment(.center).padding(.horizontal, 20)
            Spacer(minLength: 0)
        }.foregroundStyle(Color.ink).padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity).onPaper()
            .presentationDetents([.large]).onAppear {
                on = true; if let n = store.myNow { text = n.text; photo = n.file.flatMap(store.image) }
            }
            .onChange(of: picked) { _, p in
                guard let p else { return }; picked = nil
                Task { @MainActor in
                    guard let d = try? await p.loadTransferable(type: Data.self), let u = UIImage(data: d) else {
                        trouble = "That photo didn’t open."; Feel.play(.no); return
                    }
                    if PostScreen.isMade(d) { trouble = "That one was made by AI, so it stays out."; Feel.play(.no); return }
                    trouble = nil; withAnimation(.quick) { photo = u }; Feel.play(.stick)
                }
            }
            .fullScreenCover(isPresented: $shooting) {
                QuickCamera { u in
                    shooting = false; if let u { withAnimation { photo = u } }
                }.ignoresSafeArea()
            }
    }
    private func chip(_ t: String, _ i: String) -> some View {
        Label(t, systemImage: i).font(.fig(16)).padding(.horizontal, 15).frame(height: 42).background(Color.card, in: Capsule()).shadow(
            color: .ink.opacity(0.14), radius: 2, y: 1)
    }
}
/// Reading a friend's, and answering it. The answer goes in your chat.
struct NowReader: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    let friend: Friend, now: Now
    @State private var text = ""
    @State private var sent: String?
    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 8)
            VStack(spacing: 4) {
                VStack(spacing: 12) {
                    if let f = now.file {
                        Photo(print: Print(id: f.uuidString, file: f)).frame(width: 220, height: 264).clipShape(.rect(cornerRadius: 4))
                    }
                    if !now.text.isEmpty { Text(now.text).font(.fig(24)).multilineTextAlignment(.center) }
                }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 26).frame(maxWidth: 300).background {
                    Said().fill(Color.card).shadow(color: .ink.opacity(0.18), radius: 5, y: 3)
                }.overlay(alignment: .bottomTrailing) {
                    if let sent, sent.isEmoji {
                        Text(sent).font(.system(size: 58)).rotationEffect(.degrees(9)).shadow(color: .black.opacity(0.25), radius: 3, y: 3)
                            .offset(x: 18, y: 10).transition(.scale(scale: 3).combined(with: .opacity))
                    }
                }.rotationEffect(.degrees(-2))
                Button {
                    dismiss(); router.who(friend.id, friend.name, store)
                } label: {
                    VStack(spacing: 6) {
                        FaceStamp(friend: friend, size: 124); Text(friend.name).font(.fig(22))
                        Text(now.date.spoken).font(.pen(26)).foregroundStyle(Color.soft)
                    }
                }.buttonStyle(Pop()).accessibilityLabel("\(friend.name)’s profile")
            }
            Spacer(minLength: 8)
            if let sent {
                Text(sent.isEmoji ? "It’s in your chat" : "Sent \(sent)").font(.fig(19)).frame(height: 104).transition(.opacity)
            } else {
                VStack(spacing: 14) {
                    HStack(spacing: 8) {
                        ForEach(store.quickMarks, id: \.self) { e in
                            Button {
                                answer(e)
                            } label: {
                                Text(e).font(.system(size: 32)).frame(width: 50, height: 46)
                            }.buttonStyle(Pop(by: 1.25))
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Reply to \(friend.name)", text: $text).font(.fig(17)).padding(.horizontal, 18).frame(height: 48)
                            .background(Color.ink.opacity(0.07), in: Capsule())
                            .submitLabel(.send).onSubmit { answer(text) }
                        Button {
                            answer(text)
                        } label: {
                            Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.paper).frame(
                                width: 30, height: 32)
                        }.buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.flashRed).disabled(text.trimmed.isEmpty)
                            .accessibilityLabel("Send")
                    }
                }
            }
        }.foregroundStyle(Color.ink).padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).onPaper()
            .presentationDetents(now.file == nil ? [.medium, .large] : [.large]).presentationDragIndicator(.visible)
    }
    private func answer(_ t: String) {
        guard !t.trimmed.isEmpty else { return }; store.say(t, to: friend.id, quote: now.text.isEmpty ? "your photo" : now.text); text = ""
        Feel.play(t.isEmoji ? .stick : .send)
        withAnimation(.spring(duration: 0.34, bounce: 0.3)) { sent = t.isEmoji ? t : "to \(friend.name)" }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.9)); dismiss()
        }
    }
}
