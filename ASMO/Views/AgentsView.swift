#if os(macOS)
import AppKit
import SwiftUI

/// The 「Agents」 tab: everything agents generate for the person, and nothing of it on the planner's days. It opens
/// with one sentence of what is true, then one list by project → session → what the session left for the person
/// (hand-offs, yes/no questions, a question it ended on) and its plan, marked where something waits and where it is
/// done. Nothing here sends anything to an agent: the actions tick a hand-off (and untick it), answer a question,
/// make a leftover a hand-off, forget a leftover, open a session where it lives, copy its resume command, open its
/// folder.
struct AgentsScreen: View {
    let theme: PlannerTheme
    /// Says something in the planner's notice bar, with an undo.
    let announce: (String, (() -> Void)?) -> Void

    /// Off for a picture of the whole view (Debug screenshots): the content at its full height, no scrolling.
    var scrolls = true

    @State private var desk = AgentDesk.shared
    private var questions: QuestionDesk { QuestionDesk.shared }
    /// Projects and sessions the person opened or closed (the rest follow what needs them).
    @State private var opened: Set<String> = []
    @State private var closed: Set<String> = []
    @State private var showAll: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var summary: AgentBoardSummary {
        AgentBoardSummary(board: desk.board ?? AgentBoard(), questions: questions.open + questions.recentlyAnswered,
                          dismissed: desk.dismissed)
    }

    var body: some View {
        Group {
            if scrolls { ScrollView { content }.scrollIndicators(.automatic) } else { content }
        }
        // Read on opening, then every minute while it shows, and when 逐日 comes back to the front.
        .task {
            guard scrolls else { return }
            desk.opened()
            while !Task.isCancelled {
                await desk.refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await desk.refresh() }
        }
    }

    private var content: some View {
        let summary = summary
        return VStack(alignment: .leading, spacing: 0) {
            header(summary)
            if desk.board == nil, let failure = desk.failure, summary.projects.isEmpty {
                failed(failure)
            } else if !summary.isEmpty {
                rule.padding(.top, 22)
                ForEach(summary.askers) { asker in
                    askerBlock(asker)
                    rule
                }
                ForEach(summary.projects) { project in
                    projectBlock(project)
                    rule
                }
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
        .padding(.horizontal, 40)
        .padding(.top, 44)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity)
    }

    // MARK: The sentence

    private func header(_ summary: AgentBoardSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headline(summary))
                .font(.system(size: 22, weight: .semibold)).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack(spacing: 6) {
                Text(subline).font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(1)
                Button { Task { await desk.refresh() } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.quiet).frame(width: 20, height: 20).contentShape(Rectangle())
                        .rotationEffect(.degrees(desk.reading ? 360 : 0))
                        .animation(desk.reading && !reduceMotion ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                                   value: desk.reading)
                }
                .buttonStyle(.plain)
                .help("刷新")
                .disabled(desk.reading)
            }
        }
    }

    private func headline(_ summary: AgentBoardSummary) -> String {
        if desk.board == nil, summary.projects.isEmpty {
            if !desk.available { return String(localized: "agent 有问题要你拍板时，会出现在这里") }
            return desk.failure == nil ? String(localized: "正在读取 agent 会话…") : String(localized: "读不到 agent 会话")
        }
        var parts: [String] = []
        if summary.workingCount > 0 { parts.append(String(localized: "\(summary.workingCount) 个会话在干活")) }
        if summary.unfinishedCount > 0 { parts.append(String(localized: "\(summary.unfinishedCount) 个留下了没做完的事")) }
        if summary.waitingCount > 0 { parts.append(String(localized: "\(summary.waitingCount) 件事在等你")) }
        if parts.isEmpty { return String(localized: "会话都停了，也没有留下没做完的事。") }
        return parts.joined(separator: String(localized: "，")) + String(localized: "。")
    }

    private var subline: String {
        var bits: [String] = []
        if let days = desk.board?.days, days > 0 { bits.append(String(localized: "最近 \(Int(days.rounded())) 天")) }
        if let read = desk.readAt {
            let minutes = Int(Date.now.timeIntervalSince(read) / 60)
            bits.append(minutes < 1 ? String(localized: "刚刚更新") : String(localized: "\(minutes) 分钟前更新"))
        }
        if let errors = desk.board?.errors, !errors.isEmpty {
            let names = errors.keys.sorted().map { AgentSession(client: $0, id: "-").clientName }
            bits.append(String(localized: "读不了 \(names.joined(separator: "、"))"))
        }
        if desk.board != nil, let failure = desk.failure { bits.append(String(localized: "这次没读到：\(failure)")) }
        return bits.joined(separator: " · ")
    }

    private func failed(_ failure: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(failure).font(.system(size: 13)).foregroundStyle(theme.quiet).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button("重试") { Task { await desk.refresh() } }
                .buttonStyle(DesktopButtonStyle(theme: theme)).foregroundStyle(theme.accent)
        }
        .padding(.top, 18)
    }

    // MARK: Questions of their own (Rosetta's memory review)

    private func askerBlock(_ asker: AgentBoardSummary.Asker) -> some View {
        let key = "asker:" + asker.name
        let open = isOpen(key, byDefault: true)
        let suggested = asker.questions.filter { $0.isOpen && $0.suggest != nil }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { flip(key, open) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Chevron(open: open, theme: theme)
                        Text(verbatim: asker.name == "Rosetta" ? String(localized: "Rosetta 记忆审核") : String(localized: "\(asker.name) 的问题"))
                            .font(.system(size: 14.5, weight: .semibold)).foregroundStyle(theme.ink)
                        if asker.waiting > 0 {
                            Text(String(localized: "\(asker.waiting) 件等你")).font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(theme.accent)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if suggested.count > 1 {
                    QuietButton(label: String(localized: "全部按建议"), help: String(localized: "每条按写的建议处理；没有建议的留着"),
                                color: theme.accent) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            for question in suggested { if let answer = question.suggest { questions.answer(question.id, answer) } }
                        }
                    }
                }
            }
            .padding(.vertical, 11)
            if open {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(asker.questions) { QuestionRow(question: $0, theme: theme) }
                }
                .padding(.leading, 25).padding(.bottom, 12)
                .transition(.opacity)
            }
        }
    }

    // MARK: One project

    private func isOpen(_ key: String, byDefault: Bool) -> Bool {
        opened.contains(key) || (byDefault && !closed.contains(key))
    }

    private func flip(_ key: String, _ open: Bool) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
            if open { opened.remove(key); closed.insert(key) } else { closed.remove(key); opened.insert(key) }
        }
    }

    private func projectBlock(_ project: AgentBoardSummary.Project) -> some View {
        let key = "project:" + project.name
        // Opened by itself when something in it waits for the person or was left unfinished.
        let open = isOpen(key, byDefault: project.waiting > 0 || project.unfinished > 0)
        return VStack(alignment: .leading, spacing: 0) {
            Button { flip(key, open) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Chevron(open: open, theme: theme)
                    Text(verbatim: project.name).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(theme.ink)
                    if project.waiting > 0 {
                        Text(String(localized: "\(project.waiting) 件等你")).font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(theme.accent)
                    }
                    Text(verbatim: projectLine(project, open: open)).font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    waits(project.handoffs, project.questions)
                    ForEach(project.entries) { entry in sessionBlock(entry) }
                }
                .padding(.leading, 25).padding(.bottom, 12)
                .transition(.opacity)
            }
        }
    }

    /// Closed, a project with one session says what it is; open, the session's own line says it.
    private func projectLine(_ project: AgentBoardSummary.Project, open: Bool) -> String {
        var bits: [String] = []
        if project.working > 0 { bits.append(String(localized: "\(project.working) 个在干活")) }
        if project.unfinished > 0 { bits.append(String(localized: "\(project.unfinished) 个没做完")) }
        if project.entries.count == 1, open {
            return bits.joined(separator: " · ")
        } else if project.entries.count == 1, let only = project.entries.first {
            if project.working == 0 { bits.append(stateLabel(only.session.state)) }
            bits.append(only.session.clientName)
            bits.append(only.session.title)
        } else if !project.entries.isEmpty {
            bits.append(String(localized: "\(project.entries.count) 个会话"))
        }
        return bits.joined(separator: " · ")
    }

    // MARK: One session

    private func sessionBlock(_ entry: AgentBoardSummary.Entry) -> some View {
        let session = entry.session
        let key = "session:" + session.id
        let lines = steps(entry)
        let has = !lines.isEmpty || !entry.handoffs.isEmpty || !entry.questions.isEmpty
        let open = has && isOpen(key, byDefault: entry.waiting > 0 || session.state == .working || !entry.leftovers.isEmpty)
        let all = showAll.contains(key)
        return VStack(alignment: .leading, spacing: 0) {
            SessionLine(entry: entry, theme: theme, open: open, expandable: has,
                        toggle: { flip(key, open) }, jump: jump, copy: copy, reveal: reveal,
                        dismissAsk: {
                            let ask = AgentBoardSummary.askKey(session)
                            desk.dismiss([ask])
                            announce(String(localized: "「\(session.title)」不再显示为等你回复")) { desk.undismiss([ask]) }
                        },
                        dismissLeftovers: { dismiss(entry.leftovers, what: session.title) })
            if open {
                let shown = all ? lines : Array(lines.prefix(8))
                VStack(alignment: .leading, spacing: 0) {
                    waits(entry.handoffs, entry.questions)
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, line in
                        switch line {
                        case .caption(let text):
                            Text(verbatim: text).font(.system(size: 11.5)).foregroundStyle(theme.quiet).padding(.top, 5).padding(.bottom, 1)
                        case .step(let step, let leftover):
                            StepRow(step: step, leftover: leftover, theme: theme, canHandOff: desk.canHandOff,
                                    handOff: { handOff($0, from: session) },
                                    dismiss: { dismiss([$0], what: $0.text) })
                        }
                    }
                    let hidden = lines.dropFirst(shown.count).filter { if case .step = $0 { true } else { false } }.count
                    if hidden > 0 {
                        Button { withAnimation(.smooth(duration: 0.2)) { _ = showAll.insert(key) } } label: {
                            Text("还有 \(hidden) 项").font(.system(size: 12)).foregroundStyle(theme.quiet)
                                .padding(.vertical, 3).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 21).padding(.bottom, 6)
                .transition(.opacity)
            }
        }
    }

    enum Line {
        case caption(String)
        case step(AgentSession.Step, AgentBoardSummary.Leftover?)
    }

    /// A session's plan as shown: its steps (done ones kept, open ones of a stopped session as leftovers that can be
    /// handed off or forgotten), then the steps a later plan dropped.
    private func steps(_ entry: AgentBoardSummary.Entry) -> [Line] {
        let session = entry.session
        let open = Dictionary(entry.leftovers.filter { !$0.replaced }.map { ($0.text, $0) }, uniquingKeysWith: { a, _ in a })
        var lines: [Line] = []
        var done: [Line] = []
        var listed = Set<String>()
        let stopped = session.state != .working && session.dropped
        for step in session.todos {
            listed.insert(step.text)
            if step.isOpen, stopped {
                // A step left open: shown as a leftover, or not at all once the person said it's not needed.
                guard let leftover = open[step.text] else { continue }
                lines.append(.step(step, leftover))
            } else if step.isDone, stopped {
                done.append(.step(step, nil))  // after what was left, which is what matters now
            } else {
                lines.append(.step(step, nil))
            }
        }
        // Open steps the source lists without a plan entry (a plan it read only in part).
        for leftover in entry.leftovers where !leftover.replaced && !listed.contains(leftover.text) {
            lines.append(.step(AgentSession.Step(text: leftover.text, status: "pending"), leftover))
        }
        let replaced = entry.leftovers.filter(\.replaced)
        if !replaced.isEmpty {
            lines.append(.caption(String(localized: "换计划时没再提")))
            for leftover in replaced { lines.append(.step(AgentSession.Step(text: leftover.text, status: "pending"), leftover)) }
        }
        if !done.isEmpty {
            lines.append(.caption(String(localized: "做完的")))
            lines += done
        }
        return lines
    }

    /// What a project or a session left for the person: hand-offs to tick, yes/no questions to answer.
    @ViewBuilder private func waits(_ handoffs: [AgentHandoff], _ asked: [AgentQuestion]) -> some View {
        if !handoffs.isEmpty || !asked.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(asked) { question in QuestionRow(question: question, theme: theme) }
                ForEach(handoffs) { item in
                    HandoffRow(handoff: item, theme: theme, enabled: desk.canTick) { toggle(item) }
                }
            }
            .padding(.bottom, 4)
        }
    }

    // MARK: Actions

    private func toggle(_ handoff: AgentHandoff) {
        Task {
            if let failure = await desk.toggle(handoff) { announce(String(localized: "没能改：\(failure)"), nil) }
        }
    }

    private func handOff(_ leftover: AgentBoardSummary.Leftover, from session: AgentSession) {
        Task {
            if let failure = await desk.handOff(leftover.text, from: session) {
                announce(String(localized: "没能交给你：\(failure)"), nil)
            } else {
                desk.dismiss([leftover.id])
                announce(String(localized: "「\(leftover.text)」交给你了")) { desk.undismiss([leftover.id]) }
            }
        }
    }

    private func dismiss(_ leftovers: [AgentBoardSummary.Leftover], what: String) {
        let keys = leftovers.map(\.id)
        withAnimation(.smooth(duration: 0.2)) { desk.dismiss(keys) }
        announce(String(localized: "「\(what)」不用了")) { desk.undismiss(keys) }
    }

    private func jump(_ session: AgentSession) {
        if let said = AgentJumper.open(session) { announce(said, nil) }
    }

    private func copy(_ session: AgentSession) {
        guard let command = session.resumeCommand else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        announce(String(localized: "已复制继续命令，贴进终端就能接着做"), nil)
    }

    private func reveal(_ session: AgentSession) {
        guard !session.cwd.isEmpty, FileManager.default.fileExists(atPath: session.cwd) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: session.cwd, isDirectory: true))
    }

    private var rule: some View { Rectangle().fill(theme.line.opacity(0.7)).frame(height: 1) }
}

// MARK: - Pieces

/// When a session was last at work, the way the planner says days: 今天 21:13, 昨天 09:12, 11/22 11:51.
private func when(_ date: Date?) -> String {
    guard let date else { return "" }
    let calendar = Calendar.current
    let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    if calendar.isDateInToday(date) { return String(localized: "今天 \(time)") }
    if calendar.isDateInYesterday(date) { return String(localized: "昨天 \(time)") }
    let day = calendar.dateComponents([.month, .day], from: date)
    return "\(day.month ?? 0)/\(day.day ?? 0) \(time)"
}

private func stateLabel(_ state: AgentSession.State) -> String {
    switch state {
    case .working: String(localized: "在干活")
    case .idle: String(localized: "空闲")
    case .ended: String(localized: "已停")
    }
}

private struct Chevron: View {
    let open: Bool
    let theme: PlannerTheme

    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(theme.quiet)
            .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 17)
    }
}

/// Small text or icon buttons that appear on the row the pointer is over.
private struct QuietButton: View {
    let label: String
    var symbol: String?
    var help: String?
    let color: Color
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 11.5)) } else { Text(verbatim: label).font(.system(size: 12)) }
            }
            .foregroundStyle(color)
            .padding(.horizontal, symbol == nil ? 7 : 5).frame(minWidth: 24, minHeight: 24)
            .background(hovered ? color.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(help ?? label)
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// A hand-off: ticked, it stays in place struck through for the day, so a wrong tick is seen and taken back by
/// ticking again.
private struct HandoffRow: View {
    let handoff: AgentHandoff
    let theme: PlannerTheme
    let enabled: Bool
    let toggle: () -> Void

    var body: some View {
        // Read-only when the source gives no way to tick (a plain file): it looks the same, the click does nothing.
        Button { if enabled { toggle() } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                ASMOCheckbox(complete: handoff.done, theme: theme)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
                (Text(verbatim: handoff.text).foregroundColor(handoff.done ? theme.quiet : theme.ink)
                 + Text(verbatim: handoff.done ? "" : "  " + String(localized: "等你")).font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(theme.accent))
                    .font(.system(size: 13.5))
                    .strikethrough(handoff.done, color: theme.quiet)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(handoff.note.isEmpty ? String(localized: "做完了就勾掉；再点一下取消") : handoff.note)
        .accessibilityLabel(Text(verbatim: handoff.text))
        .accessibilityValue(Text(handoff.done ? String(localized: "已完成") : String(localized: "等你")))
    }
}

/// A yes/no question an agent asked (`asmo ask`): what to decide, why, what it suggests, ✗ and ✓. Answered here, it
/// stays as a quiet line with 撤销 until the asker reads the answer.
private struct QuestionRow: View {
    let question: AgentQuestion
    let theme: PlannerTheme
    private var desk: QuestionDesk { QuestionDesk.shared }

    var body: some View {
        if question.isOpen { open } else { answered }
    }

    private var yes: String { question.yesLabel ?? String(localized: "是") }
    private var no: String { question.noLabel ?? String(localized: "否") }

    private var open: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Image(systemName: "questionmark.circle").font(.system(size: 13)).foregroundStyle(theme.accent).frame(width: 17)
                Text(verbatim: question.title).font(.system(size: 13.5)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                Spacer(minLength: 8)
                answer(.no, "xmark", no)
                answer(.yes, "checkmark", yes)
            }
            Group {
                if !question.tags.isEmpty {
                    Text(verbatim: question.tags.joined(separator: " · ")).foregroundStyle(theme.quiet).font(.system(size: 11.5))
                }
                if let why = question.why, !why.isEmpty {
                    Text(String(localized: "为什么问：\(why)")).foregroundStyle(theme.quiet)
                }
                if let suggest = question.suggest {
                    (Text(suggest == .yes ? String(localized: "建议\(yes)") : String(localized: "建议\(no)"))
                        .fontWeight(.semibold).foregroundColor(theme.accent)
                     + Text(verbatim: question.reason.map { "  " + $0 } ?? "").foregroundColor(theme.ink.opacity(0.8)))
                }
            }
            .font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 26)
        }
        .padding(.vertical, 5)
    }

    private func answer(_ value: AgentQuestion.Answer, _ symbol: String, _ label: String) -> some View {
        let suggested = question.suggest == value
        return Button {
            withAnimation(.easeOut(duration: 0.2)) { desk.answer(question.id, value) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                Text(verbatim: label).font(.system(size: 12.5, weight: suggested ? .semibold : .regular))
            }
            .foregroundStyle(suggested ? theme.accent : theme.ink)
            .padding(.horizontal, 9).frame(height: 24)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(suggested ? theme.accent : theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(suggested ? String(localized: "\(label)（建议）") : label)
    }

    private var answered: some View {
        let label = question.answer == .yes ? yes : no
        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: question.answer == .yes ? "checkmark" : "xmark").font(.system(size: 10, weight: .bold))
                .foregroundStyle(theme.quiet).frame(width: 17)
            (Text(String(localized: "已\(label)")) + Text(verbatim: "  " + question.title))
                .font(.system(size: 13)).foregroundStyle(theme.quiet).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Button("撤销") { withAnimation(.easeOut(duration: 0.2)) { desk.answer(question.id, nil) } }
                .buttonStyle(.plain).font(.system(size: 12.5)).foregroundStyle(theme.accent)
        }
        .padding(.vertical, 4)
    }
}

private struct SessionLine: View {
    let entry: AgentBoardSummary.Entry
    let theme: PlannerTheme
    let open: Bool
    let expandable: Bool
    let toggle: () -> Void
    let jump: (AgentSession) -> Void
    let copy: (AgentSession) -> Void
    let reveal: (AgentSession) -> Void
    let dismissAsk: () -> Void
    let dismissLeftovers: () -> Void
    @State private var hovered = false

    var body: some View {
        let session = entry.session
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { if expandable { toggle() } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    mark.frame(width: 15)
                    (Text(verbatim: session.title).font(.system(size: 13.5, weight: .medium)).foregroundColor(theme.ink)
                     + Text(verbatim: entry.asking ? "  " + session.waiting : "").font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(theme.accent)
                     + Text(verbatim: "  " + meta).font(.system(size: 12.5)).foregroundColor(theme.quiet))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 1) {
                QuietButton(label: String(localized: "打开"), symbol: "arrow.up.forward.app",
                            help: String(localized: "到这个会话所在的地方：它的终端标签页或 App；已经停了就在终端里接着它"),
                            color: theme.ink.opacity(0.7)) { jump(session) }
                if session.resumeCommand != nil {
                    QuietButton(label: String(localized: "复制继续命令"), symbol: "doc.on.doc",
                                help: String(localized: "复制继续这个会话的命令，贴进终端就能接着做"), color: theme.quiet) { copy(session) }
                }
                if !session.cwd.isEmpty {
                    QuietButton(label: String(localized: "打开文件夹"), symbol: "folder",
                                help: String(localized: "在访达中打开 \((session.cwd as NSString).abbreviatingWithTildeInPath)"),
                                color: theme.quiet) { reveal(session) }
                }
                if entry.asking {
                    QuietButton(label: String(localized: "不用了"), help: String(localized: "不再显示为等你回复"), color: theme.quiet, action: dismissAsk)
                } else if !entry.leftovers.isEmpty {
                    QuietButton(label: String(localized: "都不用了"), help: String(localized: "这个会话留下的都不用了"), color: theme.quiet,
                                action: dismissLeftovers)
                }
            }
            .opacity(hovered ? 1 : 0)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }

    /// Asking: the accent dot; working: a filled dot; otherwise a hollow one.
    @ViewBuilder private var mark: some View {
        if entry.asking {
            Circle().fill(theme.accent).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        } else if entry.session.state == .working {
            Circle().fill(theme.ink.opacity(0.7)).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        } else {
            Circle().strokeBorder(theme.quiet.opacity(0.8), lineWidth: 1).frame(width: 6, height: 6)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        }
    }

    private var meta: String {
        let session = entry.session
        var bits = [stateLabel(session.state), session.clientName]
        if !session.todos.isEmpty { bits.append("\(session.todos.filter(\.isDone).count)/\(session.todos.count)") }
        if session.state != .working { bits.append(when(session.lastActive)) }
        if session.interrupted { bits.append(String(localized: "被你打断")) }
        if !entry.leftovers.isEmpty { bits.append(String(localized: "没做完就停了")) }
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// One step of a session's plan: done (ticked, quiet), at work, waiting to be done; a leftover of a stopped session
/// can be handed to the person or forgotten.
private struct StepRow: View {
    let step: AgentSession.Step
    let leftover: AgentBoardSummary.Leftover?
    let theme: PlannerTheme
    let canHandOff: Bool
    let handOff: (AgentBoardSummary.Leftover) -> Void
    let dismiss: (AgentBoardSummary.Leftover) -> Void
    @State private var hovered = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: step.isDone ? "checkmark" : step.status == "in_progress" ? "circle.lefthalf.filled" : "circle")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(step.isDone ? theme.quiet : theme.ink.opacity(0.55))
                .frame(width: 12)
            (Text(verbatim: leftover?.forYou == true ? String(localized: "可能要你 · ") : "").foregroundColor(theme.accent)
             + Text(verbatim: step.text).foregroundColor(step.isDone ? theme.quiet : theme.ink.opacity(0.82)))
                .font(.system(size: 12.5)).strikethrough(step.isDone, color: theme.quiet.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let leftover {
                HStack(spacing: 1) {
                    if canHandOff {
                        QuietButton(label: String(localized: "交给我"), help: String(localized: "记成这个会话交给你的事，做完在这里勾掉"),
                                    color: theme.accent) { handOff(leftover) }
                    }
                    QuietButton(label: String(localized: "不用了"), color: theme.quiet) { dismiss(leftover) }
                }
                .opacity(hovered ? 1 : 0)
            }
        }
        .frame(minHeight: 23)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}
#endif
