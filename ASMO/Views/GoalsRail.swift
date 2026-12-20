#if os(macOS)
import SwiftUI

/// 「长期目标」 beside the days: long-term goals and plans kept in one note (长期目标.md at the top of the notes folder,
/// Markdown like the rest, read and changed by agents with `asmo note 长期目标`), shown as a quiet column to the right
/// of the days that stays while they scroll. Made for doing them, not only seeing them: any step goes onto today
/// with one click (an ordinary to-do from then on), and each goal says when it was last moved forward (a to-do with
/// one of its steps' words, done or planned up to today); a week untouched shows in the accent. In a narrow window it
/// becomes one line of the goals above the days, each opening its steps.
struct GoalsRail: View {
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    /// The last day (up to today) a to-do had this title, by `GoalsRail.key`.
    let pushed: [String: PlanDate]
    let today: PlanDate
    let open: (URL) -> Void
    let addToday: (String) -> Void
    var compact = false

    @AppStorage("goalsFoldedNames") private var foldedNames = ""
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
            if compact { strip(goals, url: url) } else { rail(goals, url: url) }
        }
    }

    // MARK: The column

    private func rail(_ goals: [Goal], url: URL) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "scope").font(.system(size: 11, weight: .medium))
                Text(Self.name).font(.system(size: 12, weight: .semibold))
                Spacer()
                Button { edit(url) } label: {
                    Label("编辑", systemImage: "square.and.pencil").font(.system(size: 11.5)).labelStyle(.titleAndIcon)
                        .padding(.horizontal, 6).frame(height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("在笔记里编辑「长期目标」")
            }
            .foregroundStyle(theme.quiet)
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
            if goals.isEmpty {
                Button { edit(url) } label: {
                    Text("写下要长期推进的目标，和每个目标下一步要做的事。每一步都能一键放进今天。")
                        .font(.system(size: 12.5)).foregroundStyle(theme.quiet).multilineTextAlignment(.leading)
                        .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(goals) { goal in goalView(goal) }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 20)
                }
            }
        }
        .frame(width: 270)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.sheet)
        .overlay(alignment: .leading) { Rectangle().fill(theme.line).frame(width: 1) }
    }

    private func goalView(_ goal: Goal) -> some View {
        let folded = foldedSet.contains(goal.name)
        return VStack(alignment: .leading, spacing: 2) {
            Button { toggleFold(goal.name) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.quiet)
                        .rotationEffect(.degrees(folded ? 0 : 90)).frame(width: 10)
                    Text(goal.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                    Spacer(minLength: 4)
                    lastMoved(goal)
                }
                .padding(.horizontal, 4).frame(height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !folded {
                ForEach(goal.steps) { step in stepRow(step) }
            }
        }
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
        Text(text).font(.system(size: 11, weight: days == 0 ? .semibold : .regular))
            .foregroundStyle(days == 0 || stale ? theme.accent : theme.quiet)
            .help(days == nil ? "这个目标下的事还没有放进过哪一天" : "这个目标下的事最近一次在日程里")
    }

    private func stepRow(_ step: Step) -> some View {
        let onToday = pushed[Self.key(step.text)] == today || added.contains(step.id)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(step.done ? theme.quiet.opacity(0.5) : theme.accent.opacity(step.depth > 1 ? 0.5 : 0.85))
                .frame(width: 4, height: 4).offset(y: -2)
            Text(step.text).font(.system(size: 12.5))
                .foregroundStyle(step.done ? theme.quiet.opacity(0.7) : theme.ink.opacity(0.82))
                .strikethrough(step.done, color: theme.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if onToday {
                Text("今天").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(theme.accent)
            } else if !step.done, hovered == step.id {
                Button { add(step) } label: {
                    Text("+ 今天").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(theme.accent)
                        .padding(.horizontal, 6).frame(height: 18).background(theme.accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("把这一步放进今天的待办")
            }
        }
        .padding(.leading, 14 + CGFloat(max(0, step.depth - 1)) * 12).padding(.trailing, 4).padding(.vertical, 3)
        .background(hovered == step.id ? theme.ink.opacity(0.04) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onHover { hovered = $0 ? step.id : (hovered == step.id ? nil : hovered) }
    }

    // MARK: The narrow window: one line above the days

    private func strip(_ goals: [Goal], url: URL) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "scope").font(.system(size: 11, weight: .medium)).foregroundStyle(theme.quiet)
            ForEach(goals) { goal in
                Button { popped = popped == goal.id ? nil : goal.id } label: {
                    HStack(spacing: 4) {
                        Text(goal.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        lastMoved(goal)
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 10).frame(height: 24)
                    .overlay(Capsule().stroke(popped == goal.id ? theme.accent : theme.line))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: Binding(get: { popped == goal.id }, set: { if !$0, popped == goal.id { popped = nil } }), arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(theme.ink).padding(.bottom, 4)
                        ForEach(goal.steps) { step in stepRow(step) }
                    }
                    .padding(12).frame(width: 340)
                }
            }
            Spacer()
            Button { edit(url) } label: { Image(systemName: "square.and.pencil").font(.system(size: 11)).foregroundStyle(theme.quiet) }
                .buttonStyle(.plain).help("在笔记里编辑「长期目标」")
        }
        .padding(.horizontal, 20).frame(height: 38)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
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

    private var foldedSet: Set<String> { Set(foldedNames.split(separator: "\n").map(String.init)) }

    private func toggleFold(_ name: String) {
        var set = foldedSet
        if set.contains(name) { set.remove(name) } else { set.insert(name) }
        withAnimation(.easeInOut(duration: 0.16)) { foldedNames = set.sorted().joined(separator: "\n") }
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
