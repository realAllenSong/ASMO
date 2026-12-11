#if os(macOS)
import AppKit
import SwiftUI

/// What the window shows: the notes' home, the days (日程), a note, or Agents.
enum WindowTab: Equatable {
    case home, days, note(URL), agents
}

/// The one row of tabs under the top bar: ⌂ (the notes' home), 日程 (always there, first), the open notes, +.
/// At the far right: search (⌘P) and Agents. The tab in front has ink text, an accent icon and a short accent line
/// under it; the others are quiet. A hairline runs under the row.
struct WindowTabStrip: View {
    let tabs: [URL]
    let current: WindowTab
    let theme: PlannerTheme
    /// 日程 shows the calendar instead of the document (the quiet 文档 | 日历 switch at the right).
    let calendarShown: Bool
    let agentsAvailable: Bool
    let agentsUnseen: Bool
    let home: () -> Void
    let days: () -> Void
    let select: (URL) -> Void
    let close: (URL) -> Void
    let closeOthers: (URL) -> Void
    let new: () -> Void
    let search: () -> Void
    let agents: () -> Void
    let showCalendar: (Bool) -> Void

    static let height: CGFloat = 38

    private func isFront(_ url: URL) -> Bool {
        if case .note(let open) = current { return open.standardizedFileURL == url.standardizedFileURL }
        return false
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    StripTab(symbol: "house", title: nil, front: current == .home, theme: theme, help: String(localized: "笔记首页 ⌘2"), select: home)
                    StripTab(symbol: "calendar", title: String(localized: "日程"), front: current == .days, theme: theme,
                             help: String(localized: "日程 ⌘1"), select: days)
                    ForEach(tabs, id: \.self) { url in
                        StripTab(symbol: ExcalidrawFile.isDrawing(url.lastPathComponent) ? "scribble" : "doc",
                                 title: title(url), front: isFront(url), theme: theme, help: title(url),
                                 select: { select(url) }, close: { close(url) })
                            .contextMenu {
                                Button(String(localized: "关闭标签")) { close(url) }
                                Button(String(localized: "关闭其他标签")) { closeOthers(url) }
                                Divider()
                                Button(String(localized: "在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            }
                            .transition(.opacity)
                    }
                    Button(action: new) {
                        Image(systemName: "plus").font(.system(size: 13, weight: .regular)).foregroundStyle(theme.quiet)
                            .frame(width: 30, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(DesktopButtonStyle(theme: theme))
                    .help("新笔记 ⌘N")
                    .accessibilityLabel(Text("新笔记 ⌘N"))
                    .padding(.leading, 6)
                }
                .padding(.leading, 14)
                .frame(height: Self.height)
            }
            .scrollIndicators(.never)
            Spacer(minLength: 8)
            if current == .days {
                viewSwitch.padding(.trailing, 10)
            }
            icon("magnifyingglass", help: "搜索笔记和日程 ⌘P", selected: false, action: search)
            if agentsAvailable {
                icon("bubble.left.and.text.bubble.right", help: "Agent 会话 ⌘3", selected: current == .agents, action: agents)
                    .overlay(alignment: .topTrailing) {
                        if agentsUnseen, current != .agents {
                            Circle().fill(theme.accent).frame(width: 6, height: 6).offset(x: -4, y: 5).allowsHitTesting(false)
                        }
                    }
            }
        }
        .padding(.trailing, 12)
        .frame(height: Self.height)
        .background(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
        .animation(.easeOut(duration: 0.15), value: tabs)
    }

    /// 文档 | 日历, in small quiet type: two views of the same days.
    private var viewSwitch: some View {
        HStack(spacing: 10) {
            ForEach([false, true], id: \.self) { calendar in
                Button { showCalendar(calendar) } label: {
                    Text(calendar ? LocalizedStringKey("日历") : LocalizedStringKey("文档"))
                        .font(.system(size: 12, weight: calendarShown == calendar ? .semibold : .regular))
                        .foregroundStyle(calendarShown == calendar ? theme.ink : theme.quiet)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(calendar ? LocalizedStringKey("日程以月历显示") : LocalizedStringKey("日程以文档显示"))
            }
        }
    }

    private func icon(_ symbol: String, help: LocalizedStringKey, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(selected ? theme.accent : theme.quiet)
                .frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(DesktopButtonStyle(theme: theme))
        .help(help)
        .accessibilityLabel(Text(help))
    }

    private func title(_ url: URL) -> String {
        let name = NotesLibrary.title(of: url)
        return name.isEmpty ? String(localized: "未命名") : name
    }
}

/// One tab: icon and name; × on the one in front or under the pointer (none for ⌂ and 日程).
private struct StripTab: View {
    let symbol: String
    let title: String?
    let front: Bool
    let theme: PlannerTheme
    let help: String
    let select: () -> Void
    var close: (() -> Void)? = nil

    @State private var hovering = false

    init(symbol: String, title: String?, front: Bool, theme: PlannerTheme, help: String,
         select: @escaping () -> Void, close: (() -> Void)? = nil) {
        self.symbol = symbol
        self.title = title
        self.front = front
        self.theme = theme
        self.help = help
        self.select = select
        self.close = close
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 13, weight: .regular))
                .foregroundStyle(front ? theme.accent : theme.quiet)
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: front ? .medium : .regular))
                    .foregroundStyle(front ? theme.ink : theme.ink.opacity(hovering ? 0.8 : 0.58))
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 170, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
            }
            if let close {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(theme.quiet)
                        .frame(width: 16, height: 16).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(front || hovering ? 1 : 0)
                .help("关闭 ⌘W")
                .accessibilityLabel(Text("关闭 ⌘W"))
            }
        }
        .padding(.leading, title == nil ? 10 : 12).padding(.trailing, close == nil ? (title == nil ? 10 : 14) : 8)
        .frame(height: WindowTabStrip.height)
        .overlay(alignment: .bottom) {
            // The short accent line under the tab in front.
            if front {
                Capsule().fill(theme.accent).frame(height: 2).padding(.horizontal, title == nil ? 6 : 10)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(title ?? help))
        .accessibilityAddTraits(front ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select() }
    }
}

/// The page's contents in its left margin, no box: the year and months for 日程 (the month on screen brighter), a
/// note's headings for a note (the heading being read bold). Faint until the pointer comes over it.
struct MarginContents<Rows: View>: View {
    let theme: PlannerTheme
    @ViewBuilder let rows: () -> Rows
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("目录").font(.system(size: 12.5, weight: .medium)).foregroundStyle(theme.quiet).padding(.bottom, 14)
            rows()
        }
        .opacity(hovering ? 1 : 0.5)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }
}

/// 日程's contents: the years, the one on screen open to its months (newest first); a click goes there.
struct DaysMargin: View {
    @ObservedObject var model: PaperContentsModel
    let theme: PlannerTheme
    let today: PlanDate
    let pick: (PlanDate) -> Void

    var body: some View {
        let shown = model.visible ?? today
        let years = Array(Set(model.months.map(\.year))).sorted(by: >)
        MarginContents(theme: theme) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(years, id: \.self) { year in
                            let months = model.months.filter { $0.year == year }.sorted(by: >)
                            Button { if let first = months.last { pick(first) } } label: {
                                row(String(year), current: false, strong: year == shown.year)
                            }
                            .buttonStyle(.plain)
                            .id(year)
                            if year == shown.year {
                                ForEach(months, id: \.self) { first in
                                    let current = first.month == shown.month
                                    Button { pick(first) } label: {
                                        row(PaperContentsLabel.month(first), current: current, strong: false)
                                    }
                                    .buttonStyle(.plain)
                                    .id(PlanDate(year: first.year, month: first.month))
                                }
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.never)
                .onAppear { reader.scrollTo(PlanDate(year: shown.year, month: shown.month), anchor: .center) }
                .onChange(of: model.visible) { _, month in
                    if let month { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(month, anchor: .center) } }
                }
            }
        }
    }

    private func row(_ text: String, current: Bool, strong: Bool) -> some View {
        Text(verbatim: text)
            .font(.system(size: 13.5, weight: current ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(current ? theme.ink : strong ? theme.ink.opacity(0.75) : theme.quiet)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 27)
            .contentShape(Rectangle())
    }
}

enum PaperContentsLabel {
    /// "11月" in Chinese, "November" in English.
    static func month(_ month: PlanDate) -> String {
        guard Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true else { return "\(month.month)月" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        return (1...12).contains(month.month) ? formatter.monthSymbols[month.month - 1] : "\(month.month)"
    }

    /// 「12/10 周四」.
    static func day(_ day: PlanDate) -> String {
        let english = Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: english ? "en_US" : "zh_CN")
        formatter.dateFormat = "EEE"
        let weekday = day.date(in: Calendar.current).map(formatter.string(from:)) ?? ""
        let thisYear = Calendar.current.component(.year, from: .now)
        return (day.year == thisYear ? "" : "\(day.year)/") + "\(day.month)/\(day.day ?? 1) " + weekday
    }
}

/// Esc on the page in focus writing: set while focus is on; answers whether it took the key (the page's own uses
/// of Esc, a menu by the cursor or the [[link]] list, come first).
@MainActor
enum FocusEscape {
    static var leave: (() -> Bool)?
}

/// The empty parts of the top bar move the window, as a title bar does (the page itself doesn't: items are dragged
/// between days there).
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: A date written in a note

/// One item in the date peek.
struct DatePeekRow: Identifiable, Equatable {
    let id: UUID
    let time: String?
    let title: String
    var done: Bool
}

/// Under a date written in a note: that day's items (ticking one marks it done in the planner), and the way to the
/// day in 日程.
struct DatePeekView: View {
    let day: PlanDate
    let theme: PlannerTheme
    @State var rows: [DatePeekRow]
    let toggle: (UUID) -> Void
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: PaperContentsLabel.day(day))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.ink)
                .padding(.bottom, 8)
            if rows.isEmpty {
                Text("这天还没有安排").font(.system(size: 12.5)).foregroundStyle(theme.quiet).padding(.vertical, 4)
            }
            ForEach(rows) { row in
                Button { tap(row.id) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: row.done ? "checkmark.square" : "square")
                            .font(.system(size: 13)).foregroundStyle(theme.quiet)
                        if let time = row.time {
                            Text(verbatim: time).font(.system(size: 13).monospacedDigit())
                                .foregroundStyle(row.done ? theme.quiet : theme.accent)
                        }
                        Text(verbatim: row.title).font(.system(size: 13))
                            .foregroundStyle(row.done ? theme.quiet : theme.ink)
                            .strikethrough(row.done, color: theme.quiet)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Rectangle().fill(theme.line).frame(height: 1).padding(.top, 8).padding(.bottom, 8)
            Button(action: open) {
                HStack(spacing: 6) {
                    Text("在日程中打开")
                    Text(verbatim: "⌘点")
                }
                .font(.system(size: 11.5)).foregroundStyle(theme.quiet)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("⌘-点日期也能直接去这一天")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(width: 250, alignment: .leading)
        // The page's own colour, not the popover's material (a card of paper under the date).
        .background(theme.sheet)
        #if DEBUG
        // The Debug nav's "peektick:N" ticks row N through the same action as a click on its checkbox.
        .onAppear { DatePeek.tapRow = { index in if rows.indices.contains(index) { tap(rows[index].id) } } }
        #endif
    }

    /// A click on an item's checkbox: ticked here at once, and marked done (or not) in the planner.
    private func tap(_ id: UUID) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].done.toggle()
        toggle(id)
    }
}

/// Shows the date peek under a date in a note.
@MainActor
enum DatePeek {
    private static var popover: NSPopover?

    static func show(_ content: DatePeekView, dark: Bool, at rect: NSRect, in view: NSView) {
        close()
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingController(rootView: content.environment(\.colorScheme, dark ? .dark : .light))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: rect, of: view, preferredEdge: .maxY)
        self.popover = popover
    }

    static func close() {
        popover?.close()
        popover = nil
        #if DEBUG
        tapRow = nil
        #endif
    }

    #if DEBUG
    /// Ticks the open peek's row N as its checkbox would (set by the peek when it shows).
    static var tapRow: ((Int) -> Void)?

    /// The peek as a picture (it is a window of its own, which the window snapshot leaves out).
    static func snapshot(to url: URL) {
        guard let view = popover?.contentViewController?.view,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif
}
#endif
