#if os(macOS)
import AppKit
import SwiftUI

/// The 「Agents」 tab: what agents are doing and what they left for the person, and nothing of it on the planner's
/// days. It opens with one sentence of who is at work (no counts), then the sessions at work, each with a breathing
/// dot, what the person last said there and a way back into it; under each, what it left for the person as plain
/// lines. Nothing is ticked here: what is done goes by itself (the agent closes it), what nobody picks up goes after
/// a few days. Only questions agents asked (Rosetta's memory review) are answered here, since there is nowhere else.
struct AgentsScreen: View {
    let theme: PlannerTheme
    /// Says something in the planner's notice bar, with an undo.
    let announce: (String, (() -> Void)?) -> Void

    /// Off for a picture of the whole view (Debug screenshots): the content at its full height, no scrolling.
    var scrolls = true

    @State private var desk = AgentDesk.shared
    private var questions: QuestionDesk { QuestionDesk.shared }
    @State private var showOld = false
    @State private var showIdle = false
    @State private var showMore = false
    /// Hand-offs whose note is open.
    @State private var notes: Set<String> = []
    /// Hand-offs just sent to their session ("正在打开…" for a moment).
    @State private var opening: Set<String> = []

    private var layout: AgentsLayout {
        AgentsLayout(AgentBoardSummary(board: desk.board ?? AgentBoard(), questions: questions.open + questions.recentlyAnswered,
                                       dismissed: desk.dismissed))
    }

    var body: some View {
        Group {
            if scrolls { ScrollView { content }.scrollIndicators(.automatic) } else { content }
        }
        // Read on opening, then often while it shows (what is done leaves soon after), and when 逐日 comes back.
        .task {
            guard scrolls else { return }
            desk.opened()
            while !Task.isCancelled {
                await desk.refresh()
                desk.markSeen(layout.waitingKeys)
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .onChange(of: layout.waitingKeys) { _, keys in if scrolls { desk.markSeen(keys) } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await desk.refresh() }
        }
    }

    private var content: some View {
        let layout = layout
        return VStack(alignment: .leading, spacing: 0) {
            header(layout)
            if desk.board == nil, let failure = desk.failure, layout.isEmpty {
                failed(failure)
            }
            if !layout.isEmpty { rule.padding(.top, 30) }
            ForEach(layout.askers) { asker in askerBlock(asker) }
            if !layout.working.isEmpty {
                section(String(localized: "正在干活"))
                ForEach(layout.working) { entry in sessionBlock(entry, live: true) }
            }
            if !layout.waiting.isEmpty {
                section(String(localized: "停下来了，等你接手"))
                ForEach(layout.waiting) { entry in sessionBlock(entry, live: false) }
            }
            if !layout.loose.isEmpty {
                fold(String(localized: "早一些留下的，会话已经结束"), open: $showOld).padding(.top, 22)
                if showOld {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(layout.loose) { item in looseLine(item) }
                        Text(layout.ranked ? "做完、过期和重复的会自己收起。" : "没人接着做的，三天后自己收起。")
                            .font(.system(size: 12)).foregroundStyle(theme.quiet)
                            .padding(.top, 10)
                    }
                    .padding(.leading, 20)
                    .transition(.opacity)
                }
            }
            if !layout.more.isEmpty {
                fold(String(localized: "其余 \(layout.more.count) 条"), open: $showMore).padding(.top, layout.loose.isEmpty ? 22 : 4)
                if showMore {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(layout.more) { item in looseLine(item) }
                    }
                    .padding(.leading, 20)
                    .transition(.opacity)
                }
            }
            if !layout.idle.isEmpty {
                fold(String(localized: "空闲的会话"), open: $showIdle)
                    .padding(.top, layout.loose.isEmpty && layout.more.isEmpty ? 22 : 4)
                if showIdle {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(layout.idle) { entry in idleLine(entry) }
                    }
                    .padding(.leading, 20)
                    .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.45), value: layout)
        .frame(maxWidth: 720, alignment: .leading)
        .padding(.horizontal, 40)
        .padding(.top, 48)
        .padding(.bottom, 64)
        .frame(maxWidth: .infinity)
    }

    // MARK: The sentence

    private func header(_ layout: AgentsLayout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headline(layout))
                .font(.system(size: 22, weight: .semibold)).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !subline.isEmpty {
                Text(subline).font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(2)
            }
        }
    }

    private func headline(_ layout: AgentsLayout) -> String {
        if desk.board == nil, layout.isEmpty {
            if !desk.available { return String(localized: "agent 有问题要你拍板时，会出现在这里。") }
            return desk.failure == nil ? String(localized: "正在读取 agent 会话…") : String(localized: "读不到 agent 会话。")
        }
        let names = layout.workingProjects
        if names.isEmpty { return String(localized: "现在没有会话在干活。") }
        let joiner = ListFormatter()
        joiner.locale = AppLanguage.locale
        let list = joiner.string(from: names) ?? names.joined(separator: ", ")
        return String(localized: "\(list)正在干活。")
    }

    private var subline: String {
        var bits: [String] = []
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

    /// A quiet caption over a group (the rows above end in their own hairline).
    private func section(_ title: String) -> some View {
        Text(verbatim: title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(theme.quiet)
            .padding(.top, 26).padding(.bottom, 2)
    }

    private func fold(_ title: String, open: Binding<Bool>) -> some View {
        Button { withAnimation(.smooth(duration: 0.22)) { open.wrappedValue.toggle() } } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(theme.quiet)
                    .rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
                Text(verbatim: title).font(.system(size: 13.5)).foregroundStyle(theme.ink.opacity(0.72))
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Questions agents asked on their own (Rosetta's memory review)

    private func askerBlock(_ asker: AgentBoardSummary.Asker) -> some View {
        let suggested = asker.questions.filter { $0.isOpen && $0.suggest != nil }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: asker.name == "Rosetta" ? String(localized: "Rosetta 想记住") : String(localized: "\(asker.name) 的问题"))
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(theme.quiet)
                Spacer(minLength: 0)
                if suggested.count > 1 {
                    QuietButton(label: String(localized: "全部按建议"), help: String(localized: "每条按写的建议处理；没有建议的留着"),
                                color: theme.accent) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            for question in suggested { if let answer = question.suggest { questions.answer(question.id, answer) } }
                        }
                    }
                }
            }
            .padding(.top, 26).padding(.bottom, 4)
            ForEach(asker.questions) { QuestionRow(question: $0, theme: theme) }
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) { rule }
    }

    // MARK: Sessions

    private func place(_ session: AgentSession) -> AgentSession.Place { desk.places[session.id] ?? session.place }

    private func sessionBlock(_ entry: AgentBoardSummary.Entry, live: Bool) -> some View {
        let session = entry.session
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                LiveDot(live: live, theme: theme).padding(.top, 7)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: AgentBoardSummary.projectName(session))
                        .font(.system(size: 15.5, weight: .semibold)).foregroundStyle(theme.ink)
                    secondLine(entry)
                }
                Spacer(minLength: 12)
                let label = place(session).label
                if !label.isEmpty {
                    Text(verbatim: label).font(.system(size: 12)).foregroundStyle(theme.quiet).padding(.top, 6)
                }
                GoButton(label: String(localized: "去会话"), help: String(localized: "回到这个会话，接着做"), theme: theme, bordered: true) {
                    jump(session)
                }
            }
            ForEach(entry.handoffs) { handoff in handoffLine(handoff, session: session) }
            ForEach(entry.questions) { question in
                QuestionRow(question: question, theme: theme).padding(.leading, 24).padding(.top, 6)
            }
            ForEach(entry.leftovers) { leftover in leftoverLine(leftover, session: session) }
        }
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { rule }
        .transition(.opacity)
    }

    /// Under the project: the question it stopped on, else what the person last said there, else its title.
    @ViewBuilder private func secondLine(_ entry: AgentBoardSummary.Entry) -> some View {
        let session = entry.session
        if entry.asking {
            (Text("在等你回复：").foregroundColor(theme.accent) + Text(verbatim: session.waiting).foregroundColor(theme.ink.opacity(0.78)))
                .font(.system(size: 13.5)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        } else if !session.doing.isEmpty {
            Text("你刚说：「\(session.doing)」").font(.system(size: 13.5)).foregroundStyle(theme.ink.opacity(0.72))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        } else if !session.title.isEmpty {
            Text(verbatim: session.title).font(.system(size: 13.5)).foregroundStyle(theme.ink.opacity(0.72)).lineLimit(1)
        }
    }

    /// Something the session left for the person: a plain line (its note a click away) and a way into the session.
    private func handoffLine(_ handoff: AgentHandoff, session: AgentSession) -> some View {
        ItemLine(theme: theme, text: handoff.text, note: notes.contains(handoff.id) ? handoff.note : "",
                 status: opening.contains(handoff.id) ? String(localized: "正在打开这个会话…") : "",
                 toggleNote: handoff.note.isEmpty ? nil : { toggleNote(handoff.id) },
                 go: (String(localized: "去处理"), { markOpening(handoff.id); jump(session) }),
                 drop: desk.canTick ? { drop(handoff) } : nil)
            .padding(.leading, 24).padding(.top, 9)
            .transition(.opacity)
    }

    private func leftoverLine(_ leftover: AgentBoardSummary.Leftover, session: AgentSession) -> some View {
        ItemLine(theme: theme, text: String(localized: "没做完：\(leftover.text)"), note: "", status: "", toggleNote: nil,
                 go: (String(localized: "接着做"), { jump(session) }),
                 drop: { dismiss([leftover], what: leftover.text) })
            .padding(.leading, 24).padding(.top, 9)
            .transition(.opacity)
    }

    private func looseLine(_ item: AgentsLayout.Loose) -> some View {
        let handoff = item.handoff
        var meta = [item.project]
        if let created = handoff.created { meta.append(when(created)) }
        return ItemLine(theme: theme, text: handoff.text, note: notes.contains(handoff.id) ? handoff.note : "",
                        status: opening.contains(handoff.id) ? String(localized: "正在打开这个项目的会话…") : "",
                        meta: meta.joined(separator: " · "), hollow: false,
                        toggleNote: handoff.note.isEmpty ? nil : { toggleNote(handoff.id) },
                        go: item.session.map { session -> (String, () -> Void) in
                            (String(localized: "去会话"), { markOpening(handoff.id); jump(session) })
                        },
                        drop: desk.canTick ? { drop(handoff) } : nil)
            .padding(.vertical, 9)
            .overlay(alignment: .bottom) { rule }
            .transition(.opacity)
    }

    private func idleLine(_ entry: AgentBoardSummary.Entry) -> some View {
        let session = entry.session
        var meta: [String] = []
        if !place(session).label.isEmpty { meta.append(place(session).label) }
        meta.append(when(session.lastActive))
        let name = AgentBoardSummary.projectName(session)
        let title = session.title.isEmpty || session.title == name ? name : "\(name) · \(session.title)"
        return ItemLine(theme: theme, text: title, note: "", status: "", meta: meta.filter { !$0.isEmpty }.joined(separator: " · "),
                        hollow: false, toggleNote: nil, go: (String(localized: "去会话"), { jump(session) }), drop: nil)
            .padding(.vertical, 9)
            .overlay(alignment: .bottom) { rule }
    }

    // MARK: Actions

    private func toggleNote(_ id: String) {
        withAnimation(.smooth(duration: 0.2)) { if notes.contains(id) { notes.remove(id) } else { notes.insert(id) } }
    }

    private func markOpening(_ id: String) {
        withAnimation(.easeOut(duration: 0.2)) { _ = opening.insert(id) }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.easeOut(duration: 0.3)) { _ = opening.remove(id) }
        }
    }

    /// Not needed any more: closed at the source, gone from here.
    private func drop(_ handoff: AgentHandoff) {
        Task {
            if let failure = await desk.toggle(handoff) {
                announce(String(localized: "没能改：\(failure)"), nil)
            } else {
                announce(String(localized: "「\(handoff.text)」不用了")) {
                    var done = handoff
                    done.done = true
                    Task { _ = await desk.toggle(done) }
                }
            }
        }
    }

    private func dismiss(_ leftovers: [AgentBoardSummary.Leftover], what: String) {
        let keys = leftovers.map(\.id)
        withAnimation(.smooth(duration: 0.3)) { desk.dismiss(keys) }
        announce(String(localized: "「\(what)」不用了")) { desk.undismiss(keys) }
    }

    private func jump(_ session: AgentSession) {
        if let said = AgentJumper.open(session) { announce(said, nil) }
    }

    private var rule: some View { Rectangle().fill(theme.line.opacity(0.7)).frame(height: 1) }
}

// MARK: - Pieces

/// When something happened, the way the planner says days: 今天 21:13, 昨天 09:12, 11/22 11:51.
private func when(_ date: Date?) -> String {
    guard let date else { return "" }
    let calendar = Calendar.current
    let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(AppLanguage.locale))
    if calendar.isDateInToday(date) { return String(localized: "今天 \(time)") }
    if calendar.isDateInYesterday(date) { return String(localized: "昨天 \(time)") }
    let day = calendar.dateComponents([.month, .day], from: date)
    return "\(day.month ?? 0)/\(day.day ?? 0) \(time)"
}

/// A session at work breathes: a dot that swells and fades, with a ring going out from it. A stopped one is still.
private struct LiveDot: View {
    let live: Bool
    let theme: PlannerTheme
    @State private var breathe = false
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = live && !reduceMotion
        ZStack {
            if moving {
                Circle().fill(theme.accent).scaleEffect(ring ? 2.6 : 1).opacity(ring ? 0 : 0.4)
            }
            Circle().fill(live ? theme.accent : theme.ink.opacity(0.45))
                .scaleEffect(moving ? (breathe ? 1 : 0.72) : 1)
                .opacity(moving ? (breathe ? 1 : 0.45) : 1)
        }
        .frame(width: 9, height: 9)
        .onAppear {
            guard moving else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { breathe = true }
            withAnimation(.easeOut(duration: 2.6).repeatForever(autoreverses: false)) { ring = true }
        }
        .accessibilityHidden(true)
    }
}

/// One plain line: a small dot, the text (a click opens its note), a quiet way to go on with it, and, while the
/// pointer is over it, 不用了.
private struct ItemLine: View {
    let theme: PlannerTheme
    let text: String
    let note: String
    let status: String
    var meta: String = ""
    var hollow = true
    let toggleNote: (() -> Void)?
    let go: (String, () -> Void)?
    let drop: (() -> Void)?
    @State private var hovered = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            if hollow {
                Circle().strokeBorder(theme.quiet, lineWidth: 1.3).frame(width: 7, height: 7)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: text).font(.system(size: 14)).foregroundStyle(theme.ink.opacity(hollow ? 0.9 : 0.78))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture { toggleNote?() }
                    .help(toggleNote == nil ? "" : String(localized: "点一下看说明"))
                if !meta.isEmpty {
                    Text(verbatim: meta).font(.system(size: 12)).foregroundStyle(theme.quiet)
                }
                if !note.isEmpty {
                    Text(verbatim: note).font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .transition(.opacity)
                }
                if !status.isEmpty {
                    Text(verbatim: status).font(.system(size: 12.5)).foregroundStyle(theme.accent).transition(.opacity)
                }
            }
            Spacer(minLength: 8)
            if let drop {
                QuietButton(label: String(localized: "不用了"), symbol: "xmark", help: String(localized: "不用了，从这里拿掉"),
                            color: theme.quiet, action: drop)
                    .opacity(hovered ? 1 : 0)
            }
            if let go {
                GoButton(label: go.0, help: String(localized: "回到留下这件事的会话"), theme: theme, bordered: false, action: go.1)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}

/// 「去会话 ↗」: quiet until the pointer is over it.
private struct GoButton: View {
    let label: String
    let help: String
    let theme: PlannerTheme
    let bordered: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(verbatim: label).font(.system(size: 12.5))
                Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(theme.ink.opacity(hovered ? 1 : 0.68))
            .padding(.horizontal, bordered ? 11 : 7).frame(height: 28)
            .background(hovered && !bordered ? theme.ink.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                if bordered { RoundedRectangle(cornerRadius: 7).stroke(theme.line, lineWidth: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(help)
    }
}

/// Small text or icon buttons.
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
                if let symbol { Image(systemName: symbol).font(.system(size: 10.5, weight: .medium)) } else { Text(verbatim: label).font(.system(size: 12)) }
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

/// A yes/no question an agent asked (`asmo ask`): what to decide, why, what it suggests, and the two answers. Answered
/// here, it stays as a quiet line with 撤销 until the asker reads the answer.
private struct QuestionRow: View {
    let question: AgentQuestion
    let theme: PlannerTheme
    private var desk: QuestionDesk { QuestionDesk.shared }

    var body: some View {
        if question.isOpen { open } else { answered }
    }

    private var yes: String { question.yesLabel ?? String(localized: "是") }
    private var no: String { question.noLabel ?? String(localized: "否") }

    @State private var showDetail = false

    /// The title as written, with `**…**` drawn bold: the part to see first when scanning a list of questions.
    private var headline: AttributedString {
        var text = (try? AttributedString(markdown: question.title,
                                          options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(question.title)
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].font = .system(size: 14, weight: .semibold)
        }
        return text
    }

    private var open: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if !question.tags.isEmpty {
                    Text(verbatim: question.tags.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(theme.quiet)
                }
                Text(headline).font(.system(size: 14)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                Group {
                    if let suggest = question.suggest {
                        let label = suggest == .yes ? String(localized: "建议\(yes)") : String(localized: "建议\(no)")
                        Text(verbatim: label + (question.reason.map { " · " + $0 } ?? "")).foregroundStyle(theme.ink.opacity(0.72))
                    }
                    if let why = question.why, !why.isEmpty {
                        Text(verbatim: why).foregroundStyle(theme.quiet)
                    }
                    if let detail = question.detail, !detail.isEmpty {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { showDetail.toggle() }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: showDetail ? "chevron.down" : "chevron.right").font(.system(size: 8.5, weight: .semibold))
                                Text("原文")
                            }
                            .foregroundStyle(theme.quiet).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if showDetail {
                            Text(verbatim: detail).foregroundStyle(theme.quiet).textSelection(.enabled)
                        }
                    }
                }
                .font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            answer(.no, no)
            answer(.yes, yes)
        }
        .padding(.vertical, 7)
    }

    private func answer(_ value: AgentQuestion.Answer, _ label: String) -> some View {
        let suggested = question.suggest == value
        return Button {
            withAnimation(.easeOut(duration: 0.25)) { desk.answer(question.id, value) }
        } label: {
            Text(verbatim: label).font(.system(size: 12.5))
                .foregroundStyle(suggested ? theme.accent : theme.ink.opacity(0.8))
                .padding(.horizontal, 12).frame(height: 28)
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(suggested ? theme.accent : theme.line, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(suggested ? String(localized: "\(label)（建议）") : label)
    }

    private var answered: some View {
        let label = question.answer == .yes ? yes : no
        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            (Text(String(localized: "已\(label)")) + Text(verbatim: "  " + String(headline.characters)))
                .font(.system(size: 13)).foregroundStyle(theme.quiet).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Button("撤销") { withAnimation(.easeOut(duration: 0.2)) { desk.answer(question.id, nil) } }
                .buttonStyle(.plain).font(.system(size: 12.5)).foregroundStyle(theme.ink.opacity(0.7))
        }
        .padding(.vertical, 5)
    }
}
#endif
