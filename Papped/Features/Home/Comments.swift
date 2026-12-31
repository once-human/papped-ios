import SwiftUI

/// What you're writing: something new, an answer, or a change to your own words.
struct Speaking: Equatable { var answer: Remark?, edit: Remark? }

/// Everything said about a photo. Each comment can be liked, answered and reacted to, and yours can be changed or taken back.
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
                            Text("See \(n - some.count) more answers").font(.fig(15)).foregroundStyle(Color.soft)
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
    var body: some View {
        let own = r.byID == store.identity.id, on = store.stuck(to: r, on: pap), my = on.last { $0.byID == store.identity.id },
            liked = my?.text == "❤️"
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
                HStack(spacing: 18) {
                    Button("Reply", action: answer)
                    Button("React") { withAnimation(.spring(duration: 0.35, bounce: 0.35)) { strip.toggle() } }
                    if own {
                        Button("Edit", action: edit)
                    }
                    if !on.isEmpty { stuck(on) }
                }.font(.fig(14)).foregroundStyle(Color.soft).buttonStyle(.plain).frame(minHeight: 32)
                if strip {
                    EmojiStrip(chosen: my?.text) { m in
                        switch m {
                        case .emoji(let e): store.stick(e, on: pap, re: r.id)
                        case .art(let f): store.stick(f, on: pap, re: r.id)
                        case .face: break
                        }
                        withAnimation(.settle) { strip = false }
                    }.transition(.scale(scale: 0.4, anchor: .topLeading).combined(with: .opacity)).padding(.bottom, 4)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 0) {
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.5)) { store.stick("❤️", on: pap, re: r.id) }
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: 16, weight: .medium)).foregroundStyle(
                        liked ? Color.flashRed : Color.soft
                    ).frame(width: 40, height: 38).contentShape(Rectangle())
                }.buttonStyle(Pop()).accessibilityLabel(liked ? "Unlike this comment" : "Like this comment")
                Menu {
                    Button("Reply", systemImage: "arrowshape.turn.up.left", action: answer)
                    Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = r.text }
                    if own { Button("Edit", systemImage: "pencil", action: edit) }
                    if !own { Button("Report", systemImage: "flag", action: report) }
                    if own || store.isMine(pap) {
                        Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.settle) { store.unsay(r) } }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 15)).foregroundStyle(Color.soft).frame(width: 40, height: 30)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("More")
            }.padding(.trailing, -8)
        }.contentShape(Rectangle()).sensoryFeedback(.impact(weight: .light), trigger: my?.id)
    }
    /// What people stuck on it, and who when you tap.
    private func stuck(_ on: [Remark]) -> some View {
        Menu {
            ForEach(on) { s in Text("\(s.byID == store.identity.id ? "You" : s.by) \(s.art == nil ? s.text : "a sticker")") }
        } label: {
            HStack(spacing: 2) {
                ForEach(on.suffix(3)) { s in
                    if let a = s.art?.flip { FaceStamp(.flip(a), size: 28) } else { Text(s.text).font(.system(size: 15)) }
                }
                if on.count > 1 { Text("\(on.count)").font(.fig(13)).foregroundStyle(Color.ink) }
            }.padding(.horizontal, 8).frame(minHeight: 26).background(Color.card, in: Capsule()).shadow(
                color: .ink.opacity(0.15), radius: 1.5, y: 1)
        }.transition(.scale(scale: 0.4).combined(with: .opacity)).accessibilityLabel(
            on.map { "\($0.by) \($0.text)" }.joined(separator: ", "))
    }
}
