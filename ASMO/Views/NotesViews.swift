#if os(macOS)
import AppKit
import SwiftUI

/// One note on the page: its folder and name above the text (the name is edited in place: renames the file),
/// in one centred column that scrolls together.
struct NoteScreen: View {
    let url: URL
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    @ObservedObject var outline: NoteOutline
    let controller: PageController
    let open: (URL) -> Void
    /// The contents in the margin (off in focus).
    var showsContents = true

    var body: some View {
        GeometryReader { geometry in
            // The note's contents sit in the margin left of the text, when the window leaves room for them.
            let column = min(760, geometry.size.width - 96)
            let margin = (geometry.size.width - column) / 2
            NoteEditorView(url: url, theme: theme, library: library, outline: outline, controller: controller, open: open,
                           header: AnyView(NoteTitle(url: url, theme: theme, library: library, open: open)))
                .overlay(alignment: .topLeading) {
                    if showsContents, margin >= 190, outline.headings.count >= 2 {
                        NoteContents(outline: outline, theme: theme)
                            .frame(width: min(200, margin - 60), alignment: .leading)
                            .padding(.leading, 32).padding(.top, 36)
                            .frame(maxHeight: geometry.size.height - 20, alignment: .top)
                    }
                }
        }
    }
}

/// A note's headings beside its text: the top-level ones, and under the one being read its own subheadings (a long
/// note stays a short list). The heading being read is marked; a click goes there.
struct NoteContents: View {
    @ObservedObject var outline: NoteOutline
    let theme: PlannerTheme

    var body: some View {
        let headings = outline.headings
        // The level the note is divided at: the highest one used more than once (a single "# 标题" above the
        // sections repeats the note's name and is left out).
        let counts = Dictionary(grouping: headings, by: \.level).mapValues(\.count)
        let top = counts.keys.sorted().first { (counts[$0] ?? 0) >= 2 } ?? (headings.map(\.level).min() ?? 1)
        // Each heading's top-level section (the last top-level heading at or before it).
        var sections: [Int] = []
        var section = -1
        for (index, heading) in headings.enumerated() {
            if heading.level <= top { section = index }
            sections.append(section)
        }
        let open = outline.current.map { sections.indices.contains($0) ? sections[$0] : -1 } ?? -1
        return MarginContents(theme: theme) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(headings.enumerated()), id: \.offset) { index, heading in
                            if heading.level == top || (heading.level > top && sections[index] == open) {
                                row(heading, index: index, top: top)
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
                .onChange(of: outline.current) { _, value in
                    if let value { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(value, anchor: .center) } }
                }
            }
        }
    }

    private func row(_ heading: NoteMarkdown.Heading, index: Int, top: Int) -> some View {
        let here = outline.current == index
        let sub = heading.level > top
        return Button { outline.go?(heading.range) } label: {
            Text(heading.title)
                .font(.system(size: sub ? 12.5 : 13.5, weight: here ? .semibold : .regular))
                .foregroundStyle(here ? theme.ink : theme.quiet)
                .lineLimit(2).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, CGFloat(min(heading.level - top, 2)) * 12).padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(heading.title)
        .id(index)
    }
}

/// The folder (a path one can click back up) and the note's name.
struct NoteTitle: View {
    let url: URL
    let theme: PlannerTheme
    let library: NotesLibrary
    let open: (URL) -> Void

    @State private var title = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let folder = (library.path(of: url) as NSString).deletingLastPathComponent
            if !folder.isEmpty {
                Text(folder.replacingOccurrences(of: "/", with: "  /  ")).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.quiet)
            }
            TextField(String(localized: "未命名"), text: $title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(theme.ink)
                .lineLimit(1...3)
                .focused($focused)
                .onSubmit { rename() }
                .onChange(of: focused) { _, now in if !now { rename() } }
                // Return ends the name (the field wraps long names, but a name is one line).
                .onChange(of: title) { _, value in
                    if value.contains("\n") { title = value.replacingOccurrences(of: "\n", with: ""); focused = false }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { title = NotesLibrary.title(of: url) }
        .onChange(of: url) { _, value in title = NotesLibrary.title(of: value) }
    }

    private func rename() {
        let name = title.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != NotesLibrary.title(of: url) else { title = NotesLibrary.title(of: url); return }
        do { open(try library.rename(url, to: name)) } catch { title = NotesLibrary.title(of: url); NSSound.beep() }
    }
}

/// What a search finds, everywhere: notes by name, lines in notes, and to-dos and events on the days.
struct NoteSearch {
    struct DayHit {
        var day: PlanDate
        var title: String
        /// When, as shown: 「12/10 周四 09:30」, 「重要日期 · 3/4 周四」.
        var when: String = ""
    }

    struct Result: Identifiable {
        enum Target { case note(URL, find: String?), day(PlanDate) }
        var id: String
        var target: Target
        var symbol: String
        var title: String
        var detail: String
        /// What it is, shown before it: 笔记 (a note by name), 日程 (a day, an item, an important date), 正文 (a line in a note).
        var kind: String = ""
    }

    @MainActor static func results(_ query: String, library: NotesLibrary, days: (String) -> [DayHit]) -> [Result] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        let names = library.named(wanted).prefix(wanted.isEmpty ? 10 : 8).map {
            Result(id: "n" + $0.path, target: .note($0, find: nil), symbol: "doc.text", title: NotesLibrary.title(of: $0),
                   detail: (library.path(of: $0) as NSString).deletingLastPathComponent, kind: String(localized: "笔记"))
        }
        guard wanted.count >= 2 || (wanted.count == 1 && wanted.unicodeScalars.first.map { $0.value > 0x2E80 } == true) else {
            return Array(names)
        }
        let scheduled = days(wanted).prefix(10).map { hit in
            Result(id: "d" + hit.day.key + hit.title, target: .day(hit.day), symbol: "calendar", title: hit.title,
                   detail: hit.when.isEmpty ? hit.day.label : hit.when, kind: String(localized: "日程"))
        }
        let lines = library.search(wanted, limit: 40).map {
            Result(id: "l" + $0.id, target: .note($0.url, find: wanted), symbol: "text.magnifyingglass", title: $0.title, detail: $0.snippet,
                   kind: String(localized: "正文"))
        }
        return Array(names) + scheduled + lines
    }
}

/// ⌘P: find anything, a note by name, a line in any note, or a to-do on a day; ↑↓ to choose, Return to open.
struct NoteFinder: View {
    @ObservedObject var library: NotesLibrary
    let theme: PlannerTheme
    let days: (String) -> [NoteSearch.DayHit]
    let choose: (NoteSearch.Result) -> Void
    let create: (String) -> Void
    let close: () -> Void
    var initialQuery = ""

    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    var body: some View {
        let list = NoteSearch.results(query, library: library, days: days)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(theme.quiet)
                TextField(String(localized: "搜索笔记和日程"), text: $query)
                    .textFieldStyle(.plain).font(.system(size: 16))
                    .focused($focused)
                    .onSubmit {
                        if list.indices.contains(selected) { choose(list[selected]) }
                        else if !query.trimmingCharacters(in: .whitespaces).isEmpty { create(query.trimmingCharacters(in: .whitespaces)) }
                    }
                    .onKeyPress(.downArrow) { selected = min(selected + 1, max(0, list.count - 1)); return .handled }
                    .onKeyPress(.upArrow) { selected = max(selected - 1, 0); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
                    .onChange(of: query) { _, _ in selected = 0 }
            }
            .padding(14)
            Rectangle().fill(theme.line).frame(height: 1)
            SearchResultList(results: list, query: query, selected: selected, theme: theme, choose: choose, create: create)
                .frame(maxHeight: 420)
        }
        .frame(width: 600)
        .background(theme.sheet, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.line))
        .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
        .onAppear { focused = true; if !initialQuery.isEmpty { query = initialQuery } }
    }
}

/// The found things, one a line: what it is (a note, a line in a note, a day), its name and where it is.
struct SearchResultList: View {
    let results: [NoteSearch.Result]
    let query: String
    var selected: Int?
    let theme: PlannerTheme
    let choose: (NoteSearch.Result) -> Void
    let create: (String) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                        Button { choose(result) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(verbatim: result.kind).font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(result.kind == String(localized: "日程") ? theme.accent : theme.quiet)
                                    .frame(width: 30, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(theme.ink).lineLimit(1)
                                    if !result.detail.isEmpty {
                                        highlighted(result.detail).font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(2)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(index == selected ? theme.accent.opacity(0.12) : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(index)
                    }
                    let name = query.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty, !results.contains(where: { $0.title == name }) {
                        Button { create(name) } label: {
                            Label("新建笔记「\(name)」", systemImage: "plus").font(.system(size: 13)).foregroundStyle(theme.accent)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .onChange(of: selected) { _, value in if let value { reader.scrollTo(value) } }
        }
    }

    /// The searched words stand out in a found line.
    private func highlighted(_ line: String) -> Text {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty, let found = line.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]) else { return Text(line) }
        return Text(line[..<found.lowerBound]) + Text(line[found]).foregroundColor(theme.accent).bold() + Text(line[found.upperBound...])
    }
}

#endif
