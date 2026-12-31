import SwiftUI

/// What you're writing: something new, an answer, or a change to your own words.
struct Speaking: Equatable { var answer: Remark?, edit: Remark? }

/// Everything said about a photo, and nothing else until you touch one. Then you can answer it, stick something on it, or change your own.
struct Comments: View {
    @Environment(Store.self) private var store
    let pap: Pap
    @Binding var speaking: Speaking
    var speak: () -> Void
    var report: (Remark) -> Void
    @State private var open: Set<UUID> = []
    var body: some View {
        let all = store.threads(on: pap)
        LazyVStack(alignment: .leading, spacing: 20) {
            if all.isEmpty { Text("Nobody's said anything. Go first.").font(.pen(32)).foregroundStyle(Color.soft) }
            ForEach(all, id: \.top.id) { t in
                VStack(alignment: .leading, spacing: 14) {
                    line(t.top, root: t.top, 40)
                    let n = t.answers.count, some = open.contains(t.top.id) || n < 3 ? t.answers : Array(t.answers.suffix(1))
                    if n > some.count {
                        Button {
                            withAnimation(.settle) { _ = open.insert(t.top.id) }
                        } label: {
                            Text("See \(n - some.count) more replies").font(.fig(15)).foregroundStyle(Color.soft)
                        }.buttonStyle(.plain).padding(.leading, 52)
                    }
                    ForEach(some) { line($0, root: t.top, 30).padding(.leading, 52) }
                }
            }
        }.padding(.horizontal, 20).padding(.top, 22)
    }
    private func line(_ r: Remark, root: Remark, _ size: CGFloat) -> some View {
        CommentLine(
            pap: pap, r: r, size: size,
            answer: {
                speaking = Speaking(answer: root)
                speak()
            },
            edit: {
                speaking = Speaking(edit: r); speak()
            }, report: { report(r) }
        ).id(r.id).padding(.vertical, 2).background {
            if speaking.edit?.id == r.id { RoundedRectangle(cornerRadius: 12).fill(Color.envelope.opacity(0.5)).padding(.horizontal, -8) }
        }.transition(.opacity)
    }
}
private struct CommentLine: View {
    @Environment(Store.self) private var store
    let pap: Pap
    let r: Remark
    let size: CGFloat
    var answer: () -> Void, edit: () -> Void, report: () -> Void
    @State private var strip = false
    @State private var sure = false
    var body: some View {
        let own = r.byID == store.identity.id, on = store.stuck(to: r, on: pap), my = on.last { $0.byID == store.identity.id }
        HStack(alignment: .top, spacing: 12) {
            WhoButton(id: r.byID, name: r.by) { FaceStamp(r, store, size: size) }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    WhoButton(id: r.byID, name: r.by) { Text(own ? "You" : r.by).font(.fig(16, .semibold)) }
                    Text(r.date.formatted(.relative(presentation: .named)) + (r.edited == nil ? "" : ", changed")).font(.fig(13, .regular))
                        .foregroundStyle(
                            Color.soft
                        ).lineLimit(1)
                }
                Text(r.text).font(.fig(18, .regular)).fixedSize(horizontal: false, vertical: true)
                if !on.isEmpty { stuck(on).padding(.top, 5) }
                if strip {
                    VStack(alignment: .leading, spacing: 6) {
                        EmojiStrip(chosen: my?.text) { m in
                            switch m {
                            case .emoji(let e): store.stick(e, on: pap, re: r.id)
                            case .art(let f): store.stick(f, on: pap, re: r.id)
                            case .face: break
                            }
                            withAnimation(.settle) { strip = false }
                        }
                        Button("Reply") {
                            withAnimation(.settle) { strip = false }; answer()
                        }.font(.fig(16)).foregroundStyle(Color.ink).buttonStyle(Pop()).padding(.leading, 10).frame(minHeight: 36)
                    }.padding(.top, 6).transition(.scale(scale: 0.5, anchor: .topLeading).combined(with: .opacity))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.contentShape(Rectangle()).onTapGesture { withAnimation(.spring(duration: 0.35, bounce: 0.3)) { strip.toggle() } }.contextMenu {
            Button("Reply", systemImage: "arrowshape.turn.up.left", action: answer)
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = r.text }
            if own { Button("Change the words", systemImage: "pencil", action: edit) }
            if !own { Button("Report", systemImage: "flag", action: report) }
            if own || store.isMine(pap) {
                Button("Delete", systemImage: "trash", role: .destructive) { sure = true }
            }
            Button("React", systemImage: "face.smiling") { withAnimation(.quick) { strip = true } }
        }.confirmationDialog(
            own ? "Delete what you said?" : "Delete what \(r.by) said? It goes for everyone.", isPresented: $sure, titleVisibility: .visible
        ) {
            Button("Delete it", role: .destructive) {
                Feel.play(.gone); withAnimation(.settle) { store.unsay(r) }
            }
        }.accessibilityElement(children: .contain).feel(strip, on: .press, off: .tick).feel(my != nil, on: .stick, off: .peel)
    }
    /// What people stuck on it. Yours is the yellow one, and touching it takes it off.
    private func stuck(_ on: [Remark]) -> some View {
        HStack(spacing: 6) {
            ForEach(on.suffix(5)) { s in
                let own = s.byID == store.identity.id
                Button {
                    if own {
                        withAnimation(.spring(duration: 0.3, bounce: 0.4)) { store.unsay(s) }
                    } else {
                        withAnimation { strip.toggle() }
                    }
                } label: {
                    HStack(spacing: 3) {
                        if let a = s.art?.flip { FaceStamp(.flip(a), size: 28) } else { Text(s.text).font(.system(size: 16)) }
                        if own { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.soft) }
                    }.padding(.horizontal, 10).frame(minHeight: 34).background(own ? Color.envelope : Color.card, in: Capsule()).shadow(
                        color: .ink.opacity(0.15), radius: 1.5, y: 1)
                }.buttonStyle(Pop()).accessibilityLabel(own ? "Take back your \(s.text)" : "\(s.by) \(s.text)")
            }
        }.transition(.scale(scale: 0.4).combined(with: .opacity))
    }
}
