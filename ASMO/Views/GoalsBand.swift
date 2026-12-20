#if os(macOS)
import SwiftUI

/// 「长期目标」 at the top of the days: long-term goals and plans kept in one note (长期目标.md at the top of the notes
/// folder, Markdown like the rest, read and changed by agents with `asmo note 长期目标`), shown as a band pinned above
/// the days, in the days' own column, so each day starts from them before its own to-dos. Made for doing them: each
/// goal shows its next step (or the one already on today), and when it last moved forward (a to-do with one of its
/// steps' words, done or planned up to today; a week untouched shows in the accent). Any step goes onto today with one
/// click, an ordinary to-do from then on; a goal opens all its steps. The band folds to one line of names.
struct GoalsBand: View {
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    /// The last day (up to today) a to-do had this title, by `GoalsBand.key`.
    let pushed: [String: PlanDate]
    let today: PlanDate
    let open: (URL) -> Void
    let addToday: (String) -> Void

    @AppStorage("goalsBandFolded") private var folded = false
    @State private var hovered: String?
    @State private var added: Set<String> = []
    @State private var popped: String?

    static let name = "长期目标"

    struct Step: Identifiable { let id: String; let text: String; let depth: Int; let done: Bool }
    struct Goal: Identifiable { let id: String; let name: String; let steps: [Step] }

    var body: some View {
        if let root = library.root {
            let url = root.appendingPathComponent(Self.name + ".md")
            let goals = Self.goals(library.read(url) ?? "")
            GeometryReader { size in
                // The days' column: 820 of writing after a 112 date margin, centered, at least 40 from each side.
                let column = min(DocScrollView.textWidth, size.size.width - 80)
                let gutter = column >= 700 ? DocScrollView.gutter : 0
                HStack(alignment: .top, spacing: 0) {
                    if gutter > 0 { label(url).frame(width: gutter, alignment: .leading) }
                    content(goals, url: url, showLabel: gutter == 0)
                }
                .frame(width: max(0, column))
                .frame(maxWidth: .infinity)
            }
            .frame(height: folded || goals.isEmpty ? 40 : 66)
            .background(theme.sheet)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .animation(.easeInOut(duration: 0.16), value: folded)
        }
    }

    /// In the date margin, like a day's date: the band's name, folding it.
    private func label(_ url: URL) -> some View {
        Button { folded.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "scope").font(.system(size: 11, weight: .medium))
                Text(Self.name).font(.system(size: 12.5, weight: .semibold))
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                    .rotationEffect(.degrees(folded ? 0 : 90))
            }
            .foregroundStyle(theme.quiet)
            .frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(folded ? "展开长期目标" : "收起成一行")
    }

    @ViewBuilder private func content(_ goals: [Goal], url: URL, showLabel: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if showLabel {
                Button { folded.toggle() } label: {
                    Image(systemName: "scope").font(.system(size: 12, weight: .medium)).foregroundStyle(theme.quiet)
                        .frame(width: 26, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(Self.name)
            }
            if goals.isEmpty {
                Button { edit(url) } label: {
                    Text("写下要长期推进的目标，和每个目标下一步要做的事，每天从这里开始")
                        .font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                        .frame(height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 6) {
                        ForEach(goals) { goal in cell(goal) }
                    }
                    .padding(.vertical, 6)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            Button { edit(url) } label: {
                Image(systemName: "square.and.pencil").font(.system(size: 11.5)).foregroundStyle(theme.quiet)
                    .frame(width: 26, height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("在笔记里编辑「长期目标」")
        }
    }

    /// One goal: its name and when it last moved; unfolded, the step it is on or comes next, ready to go onto today.
    private func cell(_ goal: Goal) -> some View {
        let next = Self.next(goal, today: today, pushed: pushed, added: added)
        return VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(goal.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                    Spacer(minLength: 4)
                    lastMoved(goal)
                }
                if !folded, let next {
                    HStack(spacing: 4) {
                        Text(onToday(next) ? "今天" : "下一步").font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(onToday(next) ? theme.accent : theme.quiet)
                        Text(next.text).font(.system(size: 12)).foregroundStyle(theme.ink.opacity(0.72))
                            .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                        if !onToday(next), hovered == goal.id { plusToday(next) }
                    }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, folded ? 5 : 6)
            .frame(minWidth: 150, idealWidth: 196, maxWidth: 240, alignment: .leading)
            .background(hovered == goal.id || popped == goal.id ? theme.ink.opacity(0.05) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .onTapGesture { popped = popped == goal.id ? nil : goal.id }
        .onHover { hovered = $0 ? goal.id : (hovered == goal.id ? nil : hovered) }
        .help("看「\(goal.name)」的每一步")
        .popover(isPresented: Binding(get: { popped == goal.id }, set: { if !$0, popped == goal.id { popped = nil } }),
                 arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(goal.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(theme.ink)
                    Spacer()
                    lastMoved(goal)
                }
                .padding(.bottom, 4)
                if goal.steps.isEmpty {
                    Text("还没有写下一步，点右上角的编辑写在它下面").font(.system(size: 12)).foregroundStyle(theme.quiet)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) { ForEach(goal.steps) { step in stepRow(step) } }
                }
                .frame(maxHeight: 420)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12).frame(width: 360)
        }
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

    /// The step a goal is on: one already on today, else the first not done that has no steps under it.
    static func next(_ goal: Goal, today: PlanDate, pushed: [String: PlanDate], added: Set<String> = []) -> Step? {
        if let on = goal.steps.first(where: { !$0.done && (pushed[key($0.text)] == today || added.contains($0.id)) }) { return on }
        let steps = goal.steps
        for (i, step) in steps.enumerated() where !step.done {
            let hasChild = i + 1 < steps.count && steps[i + 1].depth > step.depth
            if !hasChild { return step }
        }
        return nil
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
        .onHover { hovered = $0 ? rowID : (hovered == rowID ? nil : hovered) }
    }

    // MARK: Actions

    private func edit(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) { try? library.write("- ", to: url) }
        open(url)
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
