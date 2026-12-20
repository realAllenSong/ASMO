#if os(macOS)
import SwiftUI

/// 「长期目标」 at the top of today: long-term goals and plans kept in one note (长期目标.md at the top of the notes
/// folder, Markdown like the rest, read and changed by agents with `asmo note 长期目标`), shown in today's entry above
/// its date and first line, so each day starts from them before its own to-dos. Folded, one line of the goals' names;
/// opened, every goal with its steps; a click on any of it writes it in place (the note's own editor), and a click
/// outside or esc is done.
///
/// Its height is told to the days, which move with it (DocCoordinator.setTodaySpace): so nothing here animates a size
/// (SwiftUI would report every in-between height, and the days followed each one); what's new only fades in.
struct GoalsSection: View {
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    let open: (URL) -> Void

    @AppStorage("goalsTodayOpen") private var opened = false
    /// Being written, in place: the note's own editor, bullets and Tab as in a note.
    @State private var writing = false
    @State private var writingHeight: CGFloat = 120
    /// The goals' height as shown: the editor starts there, so the switch doesn't jump.
    @State private var shownHeight: CGFloat = 120
    @State private var width: CGFloat = 800
    @StateObject private var outline = NoteOutline()

    static let name = "长期目标"
    /// Start or finish writing the goals in place (as 编辑 / 完成 do).
    static let write = Notification.Name("asmo.goals.write")

    struct Step: Identifiable { let id: String; let text: String; let depth: Int; let done: Bool }
    struct Goal: Identifiable { let id: String; let name: String; let steps: [Step] }

    var body: some View {
        if let root = library.root {
            let url = root.appendingPathComponent(Self.name + ".md")
            let goals = Self.goals(library.read(url) ?? "")
            VStack(alignment: .leading, spacing: 0) {
                header(goals, url: url)
                if opened {
                    Group {
                        if writing {
                            NoteEditorView(url: url, theme: theme, library: library, outline: outline, controller: nil,
                                           open: open, fits: { height in
                                               if abs(height - writingHeight) > 0.5 { writingHeight = height }
                                           }, leave: { if writing { writing = false } })
                            .frame(height: max(60, writingHeight))
                            .padding(.leading, DocScrollView.gutter - 2).padding(.trailing, 20).padding(.bottom, 12)
                            .modifier(FadeIn())
                        } else if goals.isEmpty {
                            Text("写下要长期推进的目标，和每个目标下一步要做的事")
                                .font(.system(size: 13)).foregroundStyle(theme.quiet)
                                .padding(.vertical, 8).padding(.leading, DocScrollView.gutter)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { edit(url) }
                                .modifier(FadeIn())
                        } else {
                            grid(goals)
                                .padding(.leading, DocScrollView.gutter).padding(.trailing, 20)
                                .padding(.top, 4).padding(.bottom, 14)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                                .modifier(FadeIn())
                        }
                    }
                }
            }
            .background(theme.ink.opacity(opened ? 0.035 : 0), in: RoundedRectangle(cornerRadius: 10))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onReceive(NotificationCenter.default.publisher(for: Self.write)) { _ in
                if writing { writing = false } else { edit(url) }
            }
        }
    }

    /// One line: the name in the date margin (opening and folding it), then the goals' names.
    private func header(_ goals: [Goal], url: URL) -> some View {
        HStack(spacing: 0) {
            Button { writing = false; opened.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "scope").font(.system(size: 11.5, weight: .medium))
                    Text(Self.name).font(.system(size: 13, weight: .semibold))
                    Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .bold))
                        .rotationEffect(.degrees(opened ? 90 : 0))
                        .animation(.easeInOut(duration: 0.2), value: opened)
                }
                .foregroundStyle(opened ? theme.accent : theme.quiet)
                .padding(.leading, 2)
                .frame(width: DocScrollView.gutter, height: 34, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(opened ? "收起长期目标" : "展开长期目标")
            if opened {
                Spacer(minLength: 8)
                Button { if writing { writing = false } else { edit(url) } } label: {
                    Group {
                        if writing { Text("完成").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.accent) }
                        else { Label("编辑", systemImage: "square.and.pencil").font(.system(size: 12)).labelStyle(.titleAndIcon)
                            .foregroundStyle(theme.quiet) }
                    }
                    .padding(.horizontal, 8).frame(height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(writing ? "写完了（也可以点外面或按 esc）" : "直接在这里改长期目标")
                .padding(.trailing, 12)
            } else {
                HStack(spacing: 20) {
                    if goals.isEmpty {
                        Text("写下要长期推进的目标").font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                    }
                    ForEach(goals) { goal in
                        Text(goal.name).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.ink.opacity(0.85))
                            .lineLimit(1).fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture { opened = true }
            }
        }
        .frame(height: 34)
    }

    /// The goals side by side (two columns when there's room), each with its steps; laid out the same every time.
    private func grid(_ goals: [Goal]) -> some View {
        let columns = width - DocScrollView.gutter - 20 >= 560 ? 2 : 1
        let rows = stride(from: 0, to: goals.count, by: columns).map { Array(goals[$0..<min($0 + columns, goals.count)]) }
        return Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 18) {
            ForEach(rows.indices, id: \.self) { index in
                GridRow {
                    ForEach(rows[index]) { goal in goalView(goal).frame(maxWidth: .infinity, alignment: .topLeading) }
                    if rows[index].count < columns { Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                }
            }
        }
    }

    private func goalView(_ goal: Goal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(goal.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                .padding(.bottom, 1)
                .contentShape(Rectangle())
                .onTapGesture { startWriting(at: goal.name) }
            ForEach(goal.steps) { step in stepRow(step) }
        }
        .contentShape(Rectangle())
        .onTapGesture { startWriting(at: goal.steps.last?.text ?? goal.name) }
    }

    private func stepRow(_ step: Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(step.done ? theme.quiet.opacity(0.5) : theme.accent.opacity(step.depth > 1 ? 0.5 : 0.85))
                .frame(width: 4, height: 4).offset(y: -2)
            Text(step.text).font(.system(size: 12.5))
                .foregroundStyle(step.done ? theme.quiet.opacity(0.7) : theme.ink.opacity(0.82))
                .strikethrough(step.done, color: theme.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 4 + CGFloat(max(0, step.depth - 1)) * 12)
        .contentShape(Rectangle())
        .onTapGesture { startWriting(at: step.text) }
    }

    // MARK: Actions

    /// Written in place, in today: the note is made first if there isn't one.
    private func edit(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) { try? library.write("- ", to: url) }
        startWriting()
    }

    /// Into the editor, the caret at the end of the words clicked (or where it was).
    private func startWriting(at words: String? = nil) {
        outline.pendingFind = words
        writingHeight = shownHeight
        opened = true
        writing = true
    }

    // MARK: Reading the note

    /// Top-level lines (bullets or headings) are goals; what's under them are its steps. Front matter is skipped.
    static func goals(_ text: String) -> [Goal] {
        var goals: [Goal] = []
        var name: String?
        var steps: [Step] = []
        var inFront = false
        func close() { if let name { goals.append(Goal(id: "\(goals.count)|\(name)", name: name, steps: steps)) }; steps = [] }
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            if index == 0, raw.trimmingCharacters(in: .whitespaces) == "---" { inFront = true; continue }
            if inFront { if raw.trimmingCharacters(in: .whitespaces) == "---" { inFront = false }; continue }
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            var depth = 0
            for ch in raw { if ch == "\t" { depth += 1 } else if ch == " " { depth += 0 } else { break } }
            depth += raw.prefix(while: { $0 == " " }).count / 2
            if trimmed.hasPrefix("#") {
                close(); name = clean(trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "# "))).text; continue
            }
            let (words, done) = clean(trimmed)
            guard !words.isEmpty else { continue }
            if depth == 0, !trimmed.hasPrefix("#") {
                close(); name = words
            } else if name != nil {
                steps.append(Step(id: "\(goals.count)-\(index)", text: words, depth: depth, done: done))
            }
        }
        close()
        return goals
    }

    /// A line's words without its bullet, checkbox and strike marks; done when checked or struck through.
    static func clean(_ line: String) -> (text: String, done: Bool) {
        var s = line.replacingOccurrences(of: #"^([-*+]|\d+[.)])\s+"#, with: "", options: .regularExpression)
        var done = false
        if let match = s.range(of: #"^\[([ xX])\]\s*"#, options: .regularExpression) {
            done = s[match].lowercased().contains("x"); s.removeSubrange(match)
        }
        if s.hasPrefix("~~"), s.hasSuffix("~~"), s.count > 4 { done = true }
        s = s.replacingOccurrences(of: "~~", with: "").replacingOccurrences(of: "**", with: "")
        return (s.trimmingCharacters(in: .whitespaces), done)
    }

}
/// What's new in the section fades in (only its look: its size changes at once, for the days to follow).
private struct FadeIn: ViewModifier {
    @State private var shown = false
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.24)) { shown = true } }
    }
}
#endif
