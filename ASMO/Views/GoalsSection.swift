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
    /// Goals showing all their steps (past `shownSteps`), by name.
    @State private var unfolded: Set<String> = []
    @StateObject private var outline = NoteOutline()

    static let name = "长期目标"
    /// Steps a goal shows before 「还有 N 步」: a long plan doesn't push the day away.
    static let shownSteps = 9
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

    /// The goals in two columns when there's room, packed like a page of notes: the columns come out as even as
    /// they can (by how tall each goal's title and steps are at the column's width), each keeping the goals' order,
    /// so a long goal beside short ones leaves no hole, however much is written under any of them.
    private func grid(_ goals: [Goal]) -> some View {
        let room = width - DocScrollView.gutter - 20
        let columns = room >= 960 ? 3 : room >= 560 ? 2 : 1
        let columnWidth = (room - CGFloat(columns - 1) * 28) / CGFloat(columns)
        let placed = Self.columns(goals, count: columns) {
            Self.estimatedHeight($0, width: columnWidth, all: unfolded.contains($0.name))
        }
        return HStack(alignment: .top, spacing: 28) {
            ForEach(placed.indices, id: \.self) { column in
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(placed[column]) { goal in goalView(goal) }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    /// Splits the goals into columns, each in the goals' order: two columns as even as possible (every split tried
    /// up to 14 goals; ties go to the one reading most like the list, left first), more or many goals by putting
    /// each under the shortest column so far.
    static func columns(_ goals: [Goal], count: Int, height: (Goal) -> CGFloat) -> [[Goal]] {
        guard count > 1, !goals.isEmpty else { return [goals] }
        let heights = goals.map(height)
        if count == 2, goals.count <= 14 {
            var best: (tallest: CGFloat, order: Int, mask: Int) = (.infinity, .max, 0)
            for mask in 0..<(1 << goals.count) where mask & 1 == 0 {
                var left: CGFloat = 0, right: CGFloat = 0, order = 0
                for index in goals.indices {
                    if mask & (1 << index) == 0 { left += heights[index] } else { right += heights[index]; order += index }
                }
                let tallest = max(left, right)
                if tallest < best.tallest - 0.5 || (abs(tallest - best.tallest) <= 0.5 && order < best.order) {
                    best = (tallest, order, mask)
                }
            }
            return [goals.indices.filter { best.mask & (1 << $0) == 0 }.map { goals[$0] },
                    goals.indices.filter { best.mask & (1 << $0) != 0 }.map { goals[$0] }]
        }
        var placed: [[Goal]] = Array(repeating: [], count: count)
        var sums = Array(repeating: CGFloat(0), count: count)
        for (index, goal) in goals.enumerated() {
            let shortest = sums.indices.min { sums[$0] < sums[$1] } ?? 0
            placed[shortest].append(goal)
            sums[shortest] += heights[index]
        }
        return placed
    }

    /// About how tall a goal comes out at a width: its title, then each step's lines (a CJK character about one
    /// em, other characters about half), and the space after it.
    static func estimatedHeight(_ goal: Goal, width: CGFloat, all: Bool = false) -> CGFloat {
        var height: CGFloat = 22 + 18
        let shown = all || goal.steps.count <= shownSteps + 1 ? goal.steps : Array(goal.steps.prefix(shownSteps))
        if shown.count < goal.steps.count || goal.steps.isEmpty { height += 21 }
        for step in shown {
            let room = max(80, width - 16 - CGFloat(max(0, step.depth - 1)) * 12)
            let ems = step.text.unicodeScalars.reduce(CGFloat(0)) { $0 + ($1.value > 0x2E80 ? 1 : 0.55) }
            height += max(1, ceil(ems * 12.5 / room)) * 17 + 4
        }
        return height
    }

    private func goalView(_ goal: Goal) -> some View {
        // One more than the limit isn't worth a 「还有 1 步」 line: shown.
        let all = unfolded.contains(goal.name) || goal.steps.count <= Self.shownSteps + 1
        let shown = all ? goal.steps : Array(goal.steps.prefix(Self.shownSteps))
        return VStack(alignment: .leading, spacing: 4) {
            Text(goal.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.ink)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 1)
                .contentShape(Rectangle())
                .onTapGesture { startWriting(at: goal.name) }
            if goal.steps.isEmpty {
                Text("还没写下一步").font(.system(size: 12.5)).foregroundStyle(theme.quiet.opacity(0.8))
                    .padding(.leading, 14)
            }
            ForEach(shown) { step in stepRow(step) }
            if goal.steps.count > Self.shownSteps + 1 {
                Button { if all { unfolded.remove(goal.name) } else { unfolded.insert(goal.name) } } label: {
                    HStack(spacing: 4) {
                        Text(all ? "收起" : "还有 \(goal.steps.count - shown.count) 步")
                        Image(systemName: all ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(theme.accent.opacity(0.9))
                    .padding(.leading, 14).frame(height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { startWriting(at: goal.steps.last?.text ?? goal.name) }
    }

    private func stepRow(_ step: Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(step.done ? theme.quiet.opacity(0.5) : theme.accent.opacity(step.depth > 1 ? 0.5 : 0.85))
                .frame(width: 4, height: 4).offset(y: -2)
            Text(step.text).font(.system(size: 12.5)).lineLimit(3)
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
