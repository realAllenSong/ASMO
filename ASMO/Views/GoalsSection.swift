#if os(macOS)
import SwiftUI

/// 「长期目标」 at the top of today: long-term goals and plans kept in one note (长期目标.md at the top of the notes
/// folder, Markdown like the rest, read and changed by agents with `asmo note 长期目标`), shown in today's entry above
/// its date and first line, so the day starts from them before its own to-dos. Folded, one line: each goal and when
/// it last moved forward (a to-do with one of its steps' words, done or planned up to today; a week untouched shows
/// in the accent). Opened, the whole plan: every goal with its steps, any step onto today with one click (an ordinary
/// to-do from then on).
struct GoalsSection: View {
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    /// The last day (up to today) a to-do had this title, by `GoalsSection.key`.
    let pushed: [String: PlanDate]
    let today: PlanDate
    let open: (URL) -> Void
    let addToday: (String) -> Void

    @AppStorage("goalsTodayOpen") private var opened = false
    @State private var hovered: String?
    @State private var added: Set<String> = []
    /// Being written, in place: the note's own editor, bullets and Tab as in the days.
    @State private var writing = false
    @State private var writingHeight: CGFloat = 120
    /// The goals' height as shown: the editor starts there, so the switch doesn't jump.
    @State private var shownHeight: CGFloat = 120
    @StateObject private var outline = NoteOutline()

    static let name = "长期目标"
    /// One motion for every change of the section, matched by the days moving below it.
    static let motion = Animation.timingCurve(0.65, 0, 0.35, 1, duration: 0.26)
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
                    if writing {
                        NoteEditorView(url: url, theme: theme, library: library, outline: outline, controller: nil,
                                       open: open, fits: { height in
                                           guard abs(height - writingHeight) > 0.5 else { return }
                                           withAnimation(Self.motion) { writingHeight = height }
                                       }, leave: { if writing { finish() } })
                        .frame(height: max(60, writingHeight))
                        .padding(.leading, DocScrollView.gutter - 2).padding(.trailing, 20).padding(.bottom, 12)
                        .transition(.opacity)
                    } else if goals.isEmpty {
                        Button { edit(url) } label: {
                            Text("写下要长期推进的目标，和每个目标下一步要做的事。每一步都能一键放进今天。")
                                .font(.system(size: 13)).foregroundStyle(theme.quiet)
                                .padding(.vertical, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, DocScrollView.gutter)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 28, alignment: .top)],
                                  alignment: .leading, spacing: 18) {
                            ForEach(goals) { goal in goalView(goal) }
                        }
                        .padding(.leading, DocScrollView.gutter).padding(.trailing, 20)
                        .padding(.top, 4).padding(.bottom, 14)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                        .transition(.opacity)
                    }
                }
            }
            .background(theme.ink.opacity(opened ? 0.035 : 0), in: RoundedRectangle(cornerRadius: 10))
            .onReceive(NotificationCenter.default.publisher(for: Self.write)) { _ in
                if writing { finish() } else { edit(url) }
            }
        }
    }

    /// One line: the name in the date margin (opening and folding it), then each goal and when it last moved.
    private func header(_ goals: [Goal], url: URL) -> some View {
        HStack(spacing: 0) {
            Button { withAnimation(Self.motion) { writing = false; opened.toggle() } } label: {
                HStack(spacing: 5) {
                    Image(systemName: "scope").font(.system(size: 11.5, weight: .medium))
                    Text(Self.name).font(.system(size: 13, weight: .semibold))
                    Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .bold))
                        .rotationEffect(.degrees(opened ? 90 : 0))
                }
                .foregroundStyle(opened ? theme.accent : theme.quiet)
                .padding(.leading, 2)
                .frame(width: DocScrollView.gutter, height: 34, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(opened ? "收起长期目标" : "展开长期目标")
            if opened {
                Text(writing ? "顶格一行是目标，Tab 缩进写它的每一步；点外面或按 esc 就好" : goals.isEmpty ? "" : "每天从这里开始：挑一步放进今天，点文字直接改")
                    .font(.system(size: 12)).foregroundStyle(theme.quiet)
                Spacer(minLength: 8)
                Button { if writing { finish() } else { edit(url) } } label: {
                    Group {
                        if writing { Text("完成").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.accent) }
                        else { Label("编辑", systemImage: "square.and.pencil").font(.system(size: 12)).labelStyle(.titleAndIcon)
                            .foregroundStyle(theme.quiet) }
                    }
                    .padding(.horizontal, 8).frame(height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(writing ? "写完了，回到目标和每一步" : "直接在这里改长期目标")
                .padding(.trailing, 12)
            } else {
                HStack(spacing: 18) {
                    if goals.isEmpty {
                        Text("写下要长期推进的目标").font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                    }
                    ForEach(goals) { goal in
                        HStack(spacing: 5) {
                            Text(goal.name).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.ink.opacity(0.85))
                                .lineLimit(1)
                            lastMoved(goal)
                        }
                        .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(Self.motion) { opened = true } }
            }
        }
        .frame(height: 34)
    }

    private func goalView(_ goal: Goal) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text(goal.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                Spacer(minLength: 4)
                lastMoved(goal)
            }
            .padding(.bottom, 3)
            .contentShape(Rectangle())
            .onTapGesture { startWriting(at: goal.name) }
            if goal.steps.isEmpty {
                Text("还没有写下一步").font(.system(size: 12.5)).foregroundStyle(theme.quiet)
            }
            ForEach(goal.steps) { step in stepRow(step) }
        }
        .contentShape(Rectangle())
        .onTapGesture { startWriting(at: goal.steps.last?.text ?? goal.name) }
    }

    private func onToday(_ step: Step) -> Bool { pushed[Self.key(step.text)] == today || added.contains(step.id) }

    private func plusToday(_ step: Step) -> some View {
        Button { add(step) } label: {
            Text("+ 今天").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(theme.accent)
                .padding(.horizontal, 6).frame(height: 18).background(theme.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .help("把这一步放进今天的待办")
    }

    /// "今天" / "3 天前" / "12 天没动" (a week or more, in the accent) / "还没开始".
    @ViewBuilder private func lastMoved(_ goal: Goal) -> some View {
        let days = goal.steps.compactMap { pushed[Self.key($0.text)] }.max().map { Self.daysBetween($0, today) }
        let text: String = switch days {
        case nil: String(localized: "还没开始")
        case 0?: String(localized: "今天")
        case let n?: n >= 7 ? String(localized: "\(n) 天没动") : String(localized: "\(n) 天前")
        }
        let stale = days == nil || (days ?? 0) >= 7
        Text(text).font(.system(size: 10.5, weight: days == 0 ? .semibold : .regular))
            .foregroundStyle(days == 0 || stale ? theme.accent : theme.quiet)
            .lineLimit(1).fixedSize()
            .help(days == nil ? "这个目标下的事还没有放进过哪一天" : "这个目标下的事最近一次在日程里")
    }

    private func stepRow(_ step: Step) -> some View {
        let today = onToday(step)
        let rowID = "step:" + step.id
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(step.done ? theme.quiet.opacity(0.5) : theme.accent.opacity(step.depth > 1 ? 0.5 : 0.85))
                .frame(width: 4, height: 4).offset(y: -2)
            Text(step.text).font(.system(size: 12.5))
                .foregroundStyle(step.done ? theme.quiet.opacity(0.7) : theme.ink.opacity(0.82))
                .strikethrough(step.done, color: theme.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if today {
                Text("今天").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(theme.accent)
            } else if !step.done, hovered == rowID {
                plusToday(step)
            }
        }
        .padding(.leading, 4 + CGFloat(max(0, step.depth - 1)) * 12).padding(.trailing, 4).padding(.vertical, 3)
        .background(hovered == rowID ? theme.ink.opacity(0.04) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { startWriting(at: step.text) }
        .onHover { hovered = $0 ? rowID : (hovered == rowID ? nil : hovered) }
    }

    // MARK: Actions

    /// Written in place, in today: the note is made first if there isn't one.
    private func edit(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) { try? library.write("- ", to: url) }
        startWriting()
    }

    /// Into the editor, the caret at the end of the words clicked (or the end of the plan).
    private func startWriting(at words: String? = nil) {
        outline.pendingFind = words
        writingHeight = shownHeight
        withAnimation(Self.motion) {
            opened = true
            writing = true
        }
    }

    private func finish() {
        withAnimation(Self.motion) { writing = false }
    }

    private func add(_ step: Step) {
        added.insert(step.id)
        addToday(step.text)
    }

    static func daysBetween(_ a: PlanDate, _ b: PlanDate) -> Int {
        let calendar = Calendar(identifier: .gregorian)
        guard let x = a.dayOnly.date(in: calendar), let y = b.dayOnly.date(in: calendar) else { return 0 }
        return max(0, calendar.dateComponents([.day], from: x, to: y).day ?? 0)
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

    /// How a step and a to-do's title are matched: case, spaces and punctuation don't count.
    static func key(_ text: String) -> String {
        String(clean(text).text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0.value > 0x2E80 }
            .map(Character.init))
    }
}
#endif
