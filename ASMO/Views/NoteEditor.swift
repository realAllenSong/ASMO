#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension NSAttributedString.Key {
    /// Drawn by NoteTextView instead of the characters: "bullet:DEPTH", "box:open", "box:done", "quote", "code",
    /// "front", "embed:PATH".
    static let noteDraw = NSAttributedString.Key("asmo.note.draw")
    /// The note a [[link]] opens.
    static let noteLink = NSAttributedString.Key("asmo.note.link")
    /// A picture drawn for the source it hides (a formula, a diagram, a drawing, a note inside the note).
    static let noteImage = NSAttributedString.Key("asmo.note.image")
}

/// A picture standing for source text: under its line (a block), or in the room its hidden source leaves (inline).
final class NoteImage: NSObject {
    let image: NSImage
    let size: NSSize
    let inline: Bool
    var centered = false
    /// On a white card (diagrams are drawn for white).
    var panel = false
    /// The note a click opens.
    var link: String?
    /// Where a click puts the caret to write the source (a table).
    var editAt: Int?
    /// How far in from the column's edge it's drawn (a table inside a callout).
    var indent: CGFloat = 0
    /// What it is ("math", "mermaid", "table", "note", "drawing") and the source it stands for (for the menu).
    var kind = ""
    var source: NSRange?
    /// A table's columns and rows (where each cell is drawn: a click writes in that cell).
    var grid: TableGrid?

    init(image: NSImage, size: NSSize, inline: Bool, centered: Bool = false, panel: Bool = false, link: String? = nil,
         editAt: Int? = nil, indent: CGFloat = 0, kind: String = "", source: NSRange? = nil) {
        self.kind = kind
        self.source = source
        self.image = image
        self.size = size
        self.inline = inline
        self.centered = centered
        self.panel = panel
        self.link = link
        self.editAt = editAt
        self.indent = indent
    }
}

/// Where a table's cells are, in its picture: each column's width and row's height, and how each column's words
/// are aligned.
struct TableGrid {
    var widths: [CGFloat]
    var heights: [CGFloat]
    var alignments: [NSTextAlignment]

    func cell(_ row: Int, _ column: Int) -> NSRect {
        guard row >= 0, row < heights.count, column >= 0, column < widths.count else { return .zero }
        return NSRect(x: widths[..<column].reduce(0, +), y: heights[..<row].reduce(0, +), width: widths[column], height: heights[row])
    }

    /// The cell at a point in the picture.
    func at(_ point: NSPoint) -> (row: Int, column: Int)? {
        var x: CGFloat = 0, y: CGFloat = 0
        guard let column = widths.indices.first(where: { x += widths[$0]; return point.x < x }),
              let row = heights.indices.first(where: { y += heights[$0]; return point.y < y }), point.x >= 0, point.y >= 0 else { return nil }
        return (row, column)
    }

    func alignment(_ column: Int) -> NSTextAlignment { column < alignments.count ? alignments[column] : .left }
}

/// What a note page shows besides the text: its headings (the contents in the margin).
@MainActor
final class NoteOutline: ObservableObject {
    @Published var headings: [NoteMarkdown.Heading] = []
    /// The heading the reader is under (highlighted in the sidebar).
    @Published var current: Int?
    /// Set to a heading's range to go there.
    var go: ((NSRange) -> Void)?
    /// Words to show once the next note opens (a search result).
    var pendingFind: String?
    /// Shows words in the note open now.
    var find: ((String) -> Void)?
}

/// A note, edited as the Markdown it is. The text in the editor is the file (nothing is converted, so Obsidian and
/// Git see exactly what was written); it's drawn like a document: headings large, emphasis as emphasis, bullets and
/// checkboxes drawn, pictures shown under their line, [[links]] clickable. The marks (**, ##, [[ ]]) show on the line
/// being written and hide on the others.
struct NoteEditorView: NSViewRepresentable {
    let url: URL
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    let outline: NoteOutline
    var controller: PageController?
    let open: (URL) -> Void
    /// Shown above the text, scrolling with it (the note's name).
    var header: AnyView?
    /// Set when the note is written in place inside another page (长期目标 at the top of today): it doesn't scroll
    /// (the page around it does), and its height is told here as it changes.
    var fits: ((CGFloat) -> Void)?
    /// Written in place: the writer left it (clicked outside it, or pressed esc).
    var leave: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NoteScrollView(frame: .zero)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        let view = NoteTextView(frame: .zero)
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.textContainerInset = NSSize(width: 48, height: 24)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        // ⌘F is 逐日's own find bar (PageFind), not the system's.
        view.usesFindBar = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.smartInsertDeleteEnabled = false
        view.layoutManager?.allowsNonContiguousLayout = true
        view.linkTextAttributes = [.foregroundColor: NSColor(theme.accent), .underlineStyle: NSUnderlineStyle.single.rawValue,
                                   .underlineColor: NSColor(theme.accent).withAlphaComponent(0.35), .cursor: NSCursor.pointingHand]
        view.delegate = context.coordinator
        view.textStorage?.delegate = context.coordinator
        view.coordinator = context.coordinator
        scroll.documentView = view
        if fits != nil {
            scroll.hasVerticalScroller = false
            scroll.passesScroll = true
            scroll.verticalScrollElasticity = .none
            view.embedded = true
        }
        if let header {
            let hosting = NSHostingView(rootView: AnyView(header.inAppLanguage()))
            view.addSubview(hosting)
            view.header = hosting
        }
        context.coordinator.view = view
        context.coordinator.load()
        controller?.textView = view
        outline.go = { [weak coordinator = context.coordinator] range in coordinator?.go(to: range) }
        outline.find = { [weak coordinator = context.coordinator] words in coordinator?.show(words) }
        // The heading being read is followed in the sidebar.
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main) {
            [weak coordinator = context.coordinator] _ in
            MainActor.assumeIsolated { coordinator?.scrolled() }
        }
        // A formula, diagram or drawing finished: drawn in place of its source.
        NotificationCenter.default.addObserver(forName: NoteRenders.ready, object: nil, queue: .main) { [weak coordinator = context.coordinator] _ in
            MainActor.assumeIsolated { coordinator?.restyle() }
        }
        // ⌘+ / ⌘- / ⌘0: the whole note larger or smaller.
        if fits == nil { PageZoom.follow(scroll) }
        DispatchQueue.main.async { view.window?.makeFirstResponder(view); view.layoutColumn() }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        let urlChanged = coordinator.parent.url != url
        let darkChanged = coordinator.parent.theme.dark != theme.dark
        coordinator.parent = self
        if let view = coordinator.view {
            controller?.textView = view
            if let header { view.header?.rootView = header }
            view.layoutColumn()
        }
        if urlChanged {
            coordinator.save()
            coordinator.load()
        } else if darkChanged {
            coordinator.restyle()
        } else if library.changed != coordinator.seenChange {
            coordinator.seenChange = library.changed
            coordinator.reloadIfChangedOnDisk()
        }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        coordinator.save()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: NoteEditorView
        weak var view: NoteTextView?
        var seenChange = 0
        /// The text as last read from or written to the file.
        private var saved = ""
        private var savedStamp = Date.distantPast
        private var pendingSave: DispatchWorkItem?
        private var pendingOutline: DispatchWorkItem?
        private var styling = false
        /// The line the caret was on (its marks are shown).
        var caretLine: NSRange?
        /// The table cell being written in (in a box over the table, which stays drawn as one).
        var cellEdit: CellEdit?
        /// The table as it was when its cells started being written (one undo for all of it).
        var cellOriginal: (range: NSRange, source: String)?
        /// A table an undo or a redo just changed: the caret goes beside it once the undo is done (the undo would
        /// select all of it, and a selected table shows as its source).
        private var undoneTable: NSRange?
        /// Line breaks of the file ("\r\n" files are edited with "\n" and written back with "\r\n").
        private var crlf = false

        init(_ parent: NoteEditorView) { self.parent = parent }

        var library: NotesLibrary { parent.library }
        private var theme: PlannerTheme { parent.theme }
        var ink: NSColor { NSColor(theme.ink) }
        var quiet: NSColor { NSColor(theme.quiet) }
        var accent: NSColor { NSColor(theme.accent) }

        // MARK: File

        func load() {
            guard let view else { return }
            // (The date first: a change that comes in while reading then counts as newer than what was read.)
            let stamp = library.modifiedDate(parent.url)
            var text = library.read(parent.url) ?? ""
            crlf = text.contains("\r\n")
            if crlf { text = text.replacingOccurrences(of: "\r\n", with: "\n") }
            saved = text
            savedStamp = stamp
            view.closeCellField()
            cellEdit = nil
            cellOriginal = nil
            styling = true
            view.string = text
            styling = false
            caretLine = nil
            view.engaged = false
            view.setSelectedRange(NSRange(location: 0, length: 0))
            restyle()
            layOutAll()
            view.undoManager?.removeAllActions()
            view.scroll(.zero)
            outlineNow()
            if parent.fits == nil { library.noteOpened(parent.url) } else { reportHeight() }
            if let words = parent.outline.pendingFind {
                parent.outline.pendingFind = nil
                DispatchQueue.main.async { [weak self] in self?.show(words) }
            }
        }

        /// Selects the first place the words are written and brings it into view (opened from a search).
        func show(_ words: String) {
            guard let view else { return }
            let found = (view.string as NSString).range(of: words, options: [.caseInsensitive, .diacriticInsensitive])
            guard found.location != NSNotFound else { return }
            if parent.fits != nil {
                // Written in place (a click on a line to change it): the caret at the end of those words.
                view.setSelectedRange(NSRange(location: NSMaxRange(found), length: 0))
                return
            }
            go(to: found)
            view.setSelectedRange(found)
            view.showFindIndicator(for: found)
        }

        private var trackingScroll = false

        /// Notes which heading the top of the window is under (a few times a second at most).
        func scrolled() {
            guard !trackingScroll else { return }
            trackingScroll = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.trackingScroll = false
                self?.trackHeading()
            }
        }

        private func trackHeading() {
            guard let view, let layout = view.layoutManager, let clip = view.enclosingScrollView?.contentView else { return }
            let headings = parent.outline.headings
            let top = clip.bounds.minY - view.textContainerOrigin.y + 90
            var index: Int?
            let length = view.string.utf16.count
            for (i, heading) in headings.enumerated() where heading.range.location < length {
                let glyph = layout.glyphIndexForCharacter(at: heading.range.location)
                if layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY <= top { index = i } else { break }
            }
            if parent.outline.current != index { parent.outline.current = index }
        }

        /// The paragraph style the caret's line has, for the toolbar (0 text, 1–6 a heading).
        private func publishStyle() {
            guard let view, let controller = parent.controller else { return }
            let string = view.string as NSString
            let line = string.paragraphRange(for: NSRange(location: min(view.selectedRange().location, string.length), length: 0))
            let text = string.substring(with: line)
            var level = 0
            if let match = text.range(of: #"^#{1,6}(?=\s)"#, options: .regularExpression) { level = text.distance(from: match.lowerBound, to: match.upperBound) }
            if controller.noteStyle != level { controller.noteStyle = level }
        }

        /// Writes the note if it changed (soon after typing stops, and when leaving it).
        func save() {
            pendingSave?.cancel()
            pendingSave = nil
            guard let view else { return }
            var text = view.string
            guard text != saved else { return }
            // Something else (an agent, Git, the phone) wrote the file since it was read here: both are kept. Any other
            // date counts, also one a moment after a save here: a margin of half a second once lost such a change.
            if library.modifiedDate(parent.url) != savedStamp, var disk = library.read(parent.url) {
                if disk.contains("\r\n") { disk = disk.replacingOccurrences(of: "\r\n", with: "\n") }
                let merged = TextMerge.merge(base: saved, mine: text, theirs: disk)
                if merged != text { adopt(merged) }
                text = merged
            }
            let output = crlf ? text.replacingOccurrences(of: "\n", with: "\r\n") : text
            do {
                try library.write(output, to: parent.url)
                saved = text
                savedStamp = library.modifiedDate(parent.url)
                // Changed by something else between the writing and that look: not taken for what was written here.
                if library.read(parent.url) != output { savedStamp = .distantPast }
            } catch {
                NSSound.beep()
            }
        }

        /// The whole note laid out, just after it is drawn, so the page is as tall as the note: laid out only as far
        /// as it was read, a long note's height is a guess and a fast swipe stops at the guessed end (and again further
        /// down). Lines change and are laid out again as they are written, as before.
        func layOutAll() {
            DispatchQueue.main.async { [weak self] in
                guard let view = self?.view, let layout = view.layoutManager, let container = view.textContainer else { return }
                #if DEBUG
                let started = Date.now
                defer { PerfLog.note("noteLayout", since: started) }
                #endif
                layout.ensureLayout(for: container)
            }
        }

        /// Puts a merged version in the editor, keeping the caret in the line it was in (found again by its words,
        /// nearest where it was, since lines may have come in above it).
        private func adopt(_ text: String) {
            guard let view else { return }
            let before = view.string.components(separatedBy: "\n")
            let caret = view.selectedRange().location
            var line = 0, start = 0
            for (index, words) in before.enumerated() {
                let end = start + (words as NSString).length
                if caret <= end { line = index; break }
                start = end + 1
                line = index
            }
            let column = caret - start
            let after = text.components(separatedBy: "\n")
            let mine = line < before.count ? before[line] : ""
            let target = after.indices.filter { after[$0] == mine }.min { abs($0 - line) < abs($1 - line) }
                ?? min(line, after.count - 1)
            let location = after[..<target].reduce(0) { $0 + ($1 as NSString).length + 1 }
            styling = true
            view.string = text
            styling = false
            restyle()
            layOutAll()
            view.setSelectedRange(NSRange(location: min(location + min(column, (after[target] as NSString).length), (text as NSString).length), length: 0))
            outlineNow()
        }

        private func scheduleSave() {
            pendingSave?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.save() }
            pendingSave = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }

        /// The file was written by something else (Git, the phone, an agent): read again, unless there's writing
        /// here that isn't saved yet (that wins, and is saved over it).
        func reloadIfChangedOnDisk() {
            guard let view else { return }
            let stamp = library.modifiedDate(parent.url)
            guard stamp != savedStamp else { return }
            if view.string != saved { save(); return }
            guard library.read(parent.url)?.replacingOccurrences(of: "\r\n", with: "\n") != saved else { savedStamp = stamp; return }
            let selection = view.selectedRange()
            let origin = (view.enclosingScrollView?.contentView.bounds.origin) ?? .zero
            load()
            view.setSelectedRange(NSRange(location: min(selection.location, view.string.utf16.count), length: 0))
            view.scroll(origin)
        }

        // MARK: Drawing the Markdown

        private var bodyFont: NSFont { .systemFont(ofSize: 16) }
        private var monoFont: NSFont { .monospacedSystemFont(ofSize: 13.5, weight: .regular) }
        private let hiddenFont = NSFont.systemFont(ofSize: 0.1)
        private var tableFont: NSFont { .systemFont(ofSize: 14.5) }

        private func paragraph(before: CGFloat = 0, after: CGFloat = 6, indent: CGFloat = 0) -> NSMutableParagraphStyle {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            style.paragraphSpacing = after
            style.paragraphSpacingBefore = before
            style.headIndent = indent
            style.firstLineHeadIndent = indent
            return style
        }

        /// A line that takes (almost) no room: the hidden lines of a block shown as a picture or a table's
        /// "|---|" line.
        private var flat: NSParagraphStyle {
            let style = NSMutableParagraphStyle()
            style.maximumLineHeight = 0.5
            style.lineSpacing = 0
            return style
        }

        private var base: [NSAttributedString.Key: Any] {
            [.font: bodyFont, .foregroundColor: ink, .paragraphStyle: paragraph()]
        }

        /// What a line is part of beyond itself.
        enum Block {
            case code(language: String)
            case callout(type: String, first: Bool)
            /// Lines shown as one picture: "math" between $$, "mermaid" in a ```mermaid fence.
            case rendered(kind: String, source: String, first: Bool)
            /// A table (inside a callout of that kind, or not), drawn as a picture with its cells wrapped.
            case table(callout: String?, first: Bool)
        }

        /// The blocks of the note: each line's block (by the line's start) with the whole block's range.
        func blocks(_ lines: [NoteMarkdown.Line], _ string: NSString) -> [Int: (block: Block, whole: NSRange)] {
            var result: [Int: (Block, NSRange)] = [:]
            func whole(_ from: Int, _ to: Int) -> NSRange {
                NSRange(location: lines[from].range.location, length: NSMaxRange(lines[to].range) - lines[from].range.location)
            }
            var index = 0
            while index < lines.count {
                let line = lines[index]
                let text = string.substring(with: line.range)
                switch line.kind {
                case .fence:
                    var end = index + 1
                    while end < lines.count, lines[end].kind != .fence { end += 1 }
                    let last = min(end, lines.count - 1)
                    let language = text.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "`~"))
                        .trimmingCharacters(in: .whitespaces).lowercased()
                    let range = whole(index, last)
                    if language == "mermaid", end < lines.count {
                        let source = lines[(index + 1)..<end].map { string.substring(with: $0.range) }.joined(separator: "\n")
                        for i in index...last { result[lines[i].range.location] = (.rendered(kind: "mermaid", source: source, first: i == index), range) }
                    } else {
                        for i in index...last { result[lines[i].range.location] = (.code(language: language), range) }
                    }
                    index = last + 1
                case .mathFence:
                    var end = index + 1
                    while end < lines.count, lines[end].kind != .mathFence { end += 1 }
                    let last = min(end, lines.count - 1)
                    let source = lines[(index + 1)..<max(index + 1, end)].map { string.substring(with: $0.range) }.joined(separator: "\n")
                    if end < lines.count, !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let range = whole(index, last)
                        for i in index...last { result[lines[i].range.location] = (.rendered(kind: "math", source: source, first: i == index), range) }
                    }
                    index = last + 1
                case .math:
                    // "$$x$$" on a line of its own.
                    let trimmed = text.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("$$"), trimmed.hasSuffix("$$"), trimmed.count > 4 {
                        let source = String(trimmed.dropFirst(2).dropLast(2))
                        result[line.range.location] = (.rendered(kind: "math", source: source, first: true), line.range)
                    }
                    index += 1
                case .table:
                    var end = index
                    while end + 1 < lines.count, lines[end + 1].kind == .table { end += 1 }
                    // A table has its "|---|" line second.
                    if end > index, NoteMarkdown.isTableSeparator(string.substring(with: lines[index + 1].range)) {
                        let range = whole(index, end)
                        for i in index...end { result[lines[i].range.location] = (.table(callout: nil, first: i == index), range) }
                    }
                    index = end + 1
                case .quote:
                    if let callout = NoteMarkdown.callout(text) {
                        var end = index
                        while end + 1 < lines.count, lines[end + 1].kind == .quote { end += 1 }
                        let range = whole(index, end)
                        for i in index...end { result[lines[i].range.location] = (.callout(type: callout.type, first: i == index), range) }
                        // A table inside the callout ("> | a | b |"): its rows are one table, drawn on the callout.
                        var row = index + 1
                        while row <= end {
                            var last = row
                            func isRow(_ i: Int) -> Bool {
                                NoteMarkdown.unquoted(string.substring(with: lines[i].range)).text.trimmingCharacters(in: .whitespaces).hasPrefix("|")
                            }
                            guard isRow(row) else { row += 1; continue }
                            while last + 1 <= end, isRow(last + 1) { last += 1 }
                            if last > row, NoteMarkdown.isTableSeparator(NoteMarkdown.unquoted(string.substring(with: lines[row + 1].range)).text) {
                                let rows = whole(row, last)
                                for i in row...last { result[lines[i].range.location] = (.table(callout: callout.type, first: i == row), rows) }
                            }
                            row = last + 1
                        }
                        index = end + 1
                    } else {
                        index += 1
                    }
                default:
                    index += 1
                }
            }
            return result
        }

        /// The caret is in this block (its source shows, to be written).
        private func editing(_ range: NSRange) -> Bool {
            // A table whose cell is being written in stays drawn as a table.
            if cellEdit?.table == range.location { return false }
            guard let caretLine else { return false }
            return NSIntersectionRange(caretLine, NSRange(location: range.location, length: max(range.length, 1))).length > 0
                || (caretLine.location >= range.location && caretLine.location <= NSMaxRange(range))
        }

        /// Draws the whole note again.
        func restyle() {
            guard let storage = view?.textStorage else { return }
            view?.linkedPictures = [:]
            view?.editablePictures = [:]
            view?.drawn = [:]
            view?.hideHoverBar()
            styling = true
            storage.beginEditing()
            let lines = NoteMarkdown.lines(storage.string)
            let found = blocks(lines, storage.string as NSString)
            for line in lines { style(line, block: found[line.range.location], in: storage) }
            storage.endEditing()
            styling = false
            view?.typingAttributes = base
            view?.needsDisplay = true
            view?.placeCellField()
        }

        /// Draws again the lines a range touches (after an edit, or the caret moving on or off them), and the whole
        /// of any block (table, formula, callout…) they are in.
        func restyle(around range: NSRange) {
            guard let storage = view?.textStorage, storage.length >= 0 else { return }
            let string = storage.string as NSString
            var covered = string.paragraphRange(for: NSRange(location: min(range.location, string.length), length: min(range.length, max(0, string.length - range.location))))
            let lines = NoteMarkdown.lines(storage.string)
            let found = blocks(lines, string)
            for line in lines where touches(line, covered) {
                if let whole = found[line.range.location]?.whole { covered = NSUnionRange(covered, whole) }
            }
            styling = true
            storage.beginEditing()
            for line in lines where touches(line, covered) {
                style(line, block: found[line.range.location], in: storage)
            }
            storage.endEditing()
            styling = false
            view?.needsDisplay = true
        }

        private func touches(_ line: NoteMarkdown.Line, _ covered: NSRange) -> Bool {
            NSIntersectionRange(NSRange(location: line.range.location, length: max(line.range.length, 1)), covered).length > 0
                || (line.range.location >= covered.location && line.range.location <= NSMaxRange(covered))
        }

        private func style(_ line: NoteMarkdown.Line, block: (block: Block, whole: NSRange)?, in storage: NSTextStorage) {
            let string = storage.string as NSString
            // The line with its break (attributes of the break set the paragraph's spacing).
            var whole = line.range
            if NSMaxRange(whole) < string.length { whole.length += 1 }
            guard NSMaxRange(whole) <= storage.length else { return }
            let showMarks = caretLine.map { NSIntersectionRange($0, whole).length > 0 || $0.location == line.range.location } ?? false
            // A formula or diagram, not being written: its picture instead of its lines.
            if case .rendered(let kind, let source, let first)? = block?.block, let range = block?.whole, !editing(range),
               let image = kind == "math" ? NoteRenders.shared.math(source, display: true, color: ink) : NoteRenders.shared.mermaid(source) {
                storage.setAttributes([.font: hiddenFont, .foregroundColor: NSColor.clear, .paragraphStyle: flat], range: whole)
                if first {
                    let size = fitted(image.size, maxHeight: kind == "math" ? 400 : 640)
                    let style = paragraph(before: 4, after: size.height + 12)
                    style.lineSpacing = 0
                    storage.addAttributes([.paragraphStyle: style,
                                           .noteImage: NoteImage(image: image, size: size, inline: false, centered: kind == "math", panel: kind == "mermaid",
                                                                 kind: kind, source: range)],
                                          range: whole)
                }
                return
            }
            // A table, not being written: drawn as a table (cells wrap to fit the column); its lines step aside.
            if case .table(let callout, let first)? = block?.block, let range = block?.whole, !editing(range) {
                storage.setAttributes([.font: hiddenFont, .foregroundColor: NSColor.clear, .paragraphStyle: flat], range: whole)
                if let callout { storage.addAttribute(.noteDraw, value: "callout:" + callout, range: whole) }
                if first {
                    let indent: CGFloat = callout == nil ? 0 : 16
                    let source = string.substring(with: range)
                    // The cell being written in is left empty: its words are in the box over it.
                    let hidden = cellEdit.flatMap { $0.table == range.location ? ($0.row, $0.column) : nil }
                    let (image, grid) = tableImage(source, width: max(200, (view?.columnWidth ?? 760) - 4 - indent * 1.75), hidden: hidden)
                    let style = paragraph(before: 4, after: image.size.height + 12)
                    style.lineSpacing = 0
                    let picture = NoteImage(image: image, size: image.size, inline: false, editAt: range.location, indent: indent,
                                            kind: "table", source: range)
                    picture.grid = grid
                    storage.addAttributes([.paragraphStyle: style, .noteImage: picture], range: whole)
                }
                return
            }
            var attributes = base
            switch line.kind {
            case .heading(let level):
                let sizes: [CGFloat] = [26, 22, 19, 17, 16, 16]
                attributes[.font] = NSFont.systemFont(ofSize: sizes[min(level, 6) - 1], weight: .bold)
                attributes[.paragraphStyle] = paragraph(before: level <= 2 ? 14 : 8, after: 6)
            case .code, .fence:
                attributes[.font] = monoFont
                attributes[.paragraphStyle] = paragraph(after: 0, indent: 14)
                attributes[.noteDraw] = "code"
                if case .fence = line.kind { attributes[.foregroundColor] = quiet }
            case .frontmatter:
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
                attributes[.foregroundColor] = quiet
                attributes[.paragraphStyle] = paragraph(after: 0, indent: 12)
                attributes[.noteDraw] = "front"
            case .math, .mathFence:
                attributes[.font] = monoFont
                attributes[.foregroundColor] = accent
                attributes[.paragraphStyle] = paragraph(after: 2, indent: 12)
            case .table:
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
                attributes[.paragraphStyle] = paragraph(after: 0)
            case .quote:
                if case .table(let type?, _)? = block?.block {
                    // A table in a callout, being written: its source, on the callout.
                    attributes[.font] = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular)
                    let style = paragraph(after: 0, indent: 16)
                    style.tailIndent = -12
                    attributes[.paragraphStyle] = style
                    attributes[.noteDraw] = "callout:" + type
                } else if case .callout(let type, let first)? = block?.block, NoteTextView.isLede(type) {
                    // A summary reads as a quiet first paragraph under the title: no box, no bar, no colour; its
                    // 「摘要」 line folds away unless the caret is in it.
                    let style = paragraph(before: 0, after: 0, indent: 0)
                    if first { style.maximumLineHeight = 1; style.minimumLineHeight = 1 }
                    attributes[.paragraphStyle] = style
                    attributes[.foregroundColor] = quiet
                } else if case .callout(let type, let first)? = block?.block {
                    let style = paragraph(before: first ? 4 : 0, after: 0, indent: 0)
                    attributes[.paragraphStyle] = style
                    attributes[.noteDraw] = "callout:" + type
                } else {
                    attributes[.foregroundColor] = quiet
                    attributes[.paragraphStyle] = paragraph(indent: 16)
                }
            case .rule:
                attributes[.foregroundColor] = quiet
                attributes[.paragraphStyle] = paragraph(before: 6, after: 10)
                if !showMarks { attributes[.font] = NSFont.systemFont(ofSize: 8); attributes[.foregroundColor] = NSColor.clear }
                attributes[.noteDraw] = "rule"
            default:
                break
            }
            storage.setAttributes(attributes, range: whole)
            if case .embed(let target) = line.kind {
                embed(target, line: line, showMarks: showMarks, in: storage)
                return
            }
            if case .callout(_, let first)? = block?.block {
                decorateCallout(line, first: first, showMarks: false, in: storage)
                if !first { decorateQuoted(line, showMarks: false, in: storage) }
            } else if let marker = line.marker {
                decorateMarker(line, marker: marker, showMarks: showMarks, in: storage)
                if case .quote = line.kind { decorateQuoted(line, showMarks: showMarks, in: storage) }
            }
            switch line.kind {
            case .code:
                if case .code(let language)? = block?.block { colourCode(line, language: language, in: storage) }
                return
            case .fence, .frontmatter, .math, .mathFence, .rule:
                return
            case .task(_, let done) where done:
                let words = NSRange(location: NSMaxRange(line.marker ?? line.range), length: NSMaxRange(line.range) - NSMaxRange(line.marker ?? line.range))
                if words.length > 0 {
                    storage.addAttributes([.foregroundColor: quiet, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: words)
                }
            default:
                break
            }
            for span in NoteMarkdown.spans(in: string, line: line.range) { decorate(span, showMarks: showMarks, in: storage) }
        }

        /// A picture's size on the page: no wider than the column, no taller than `maxHeight`.
        private func fitted(_ size: NSSize, maxHeight: CGFloat) -> NSSize {
            let width = max(200, (view?.columnWidth ?? 760) - 4)
            var result = size
            if result.width > width { result = NSSize(width: width, height: result.height * width / result.width) }
            if result.height > maxHeight { result = NSSize(width: result.width * maxHeight / result.height, height: maxHeight) }
            return result
        }

        private func hide(_ range: NSRange, in storage: NSTextStorage) {
            guard range.length > 0 else { return }
            storage.addAttributes([.font: hiddenFont, .foregroundColor: NSColor.clear], range: range)
        }

        /// "> [!tip] Title": the marks go, the title (or the kind, when there's none) shows bold in the callout's
        /// colour; the other lines lose their "> ".
        private func decorateCallout(_ line: NoteMarkdown.Line, first: Bool, showMarks: Bool, in storage: NSTextStorage) {
            let string = storage.string as NSString
            let text = string.substring(with: line.range)
            if first, let callout = NoteMarkdown.callout(text) {
                if NoteTextView.isLede(callout.type) {
                    if showMarks { storage.addAttribute(.foregroundColor, value: quiet, range: line.range) } else { hide(line.range, in: storage) }
                    return
                }
                let colour = quiet
                let marker = NSRange(location: line.range.location + callout.marker.location, length: callout.marker.length)
                let title = NSRange(location: line.range.location + callout.title.location, length: callout.title.length)
                let bold = NSFont.systemFont(ofSize: 15.5, weight: .semibold)
                if showMarks {
                    storage.addAttribute(.foregroundColor, value: quiet, range: marker)
                    storage.addAttributes([.font: bold, .foregroundColor: colour], range: title)
                } else if title.length > 0 {
                    hide(NSRange(location: marker.location, length: title.location - marker.location), in: storage)
                    storage.addAttributes([.font: bold, .foregroundColor: colour], range: title)
                } else {
                    // No title: the kind's name shows ("tip"), the brackets don't.
                    let kind = (text as NSString).range(of: callout.type, options: .caseInsensitive, range: callout.marker)
                    let shown = NSRange(location: line.range.location + kind.location, length: kind.length)
                    hide(NSRange(location: marker.location, length: shown.location - marker.location), in: storage)
                    hide(NSRange(location: NSMaxRange(shown), length: NSMaxRange(marker) - NSMaxRange(shown)), in: storage)
                    storage.addAttributes([.font: bold, .foregroundColor: colour], range: shown)
                }
                return
            }
            guard let marker = line.marker else { return }
            if showMarks { storage.addAttribute(.foregroundColor, value: quiet, range: marker) } else { hide(marker, in: storage) }
        }

        /// Keywords, strings, comments and numbers in their colours.
        private func colourCode(_ line: NoteMarkdown.Line, language: String, in storage: NSTextStorage) {
            let hash: Set<String> = ["python", "py", "sh", "bash", "zsh", "shell", "console", "yaml", "yml", "ruby", "rb", "r", "toml",
                                     "perl", "dockerfile", "makefile", "make", "conf", "nginx", "powershell", "ps1", "julia", "elixir"]
            let text = (storage.string as NSString).substring(with: line.range)
            let dark = theme.dark
            for token in NoteMarkdown.codeTokens(text, hashComments: hash.contains(language)) {
                let colour: NSColor
                switch token.kind {
                case .keyword: colour = dark ? NSColor(red: 0.98, green: 0.47, blue: 0.67, alpha: 1) : NSColor(red: 0.68, green: 0.1, blue: 0.45, alpha: 1)
                case .string: colour = dark ? NSColor(red: 0.6, green: 0.84, blue: 0.5, alpha: 1) : NSColor(red: 0.13, green: 0.5, blue: 0.13, alpha: 1)
                case .comment: colour = quiet
                case .number: colour = dark ? NSColor(red: 0.98, green: 0.72, blue: 0.42, alpha: 1) : NSColor(red: 0.7, green: 0.38, blue: 0.0, alpha: 1)
                }
                storage.addAttribute(.foregroundColor, value: colour, range: NSRange(location: line.range.location + token.range.location, length: token.range.length))
            }
        }

        private func decorateMarker(_ line: NoteMarkdown.Line, marker: NSRange, showMarks: Bool, in storage: NSTextStorage,
                                    base: CGFloat = 0) {
            let string = storage.string as NSString
            switch line.kind {
            case .heading:
                if showMarks { storage.addAttribute(.foregroundColor, value: quiet, range: marker) } else { hide(marker, in: storage) }
            case .bullet(let depth, let ordered):
                let indent = base + CGFloat(depth) * 22
                storage.addAttribute(.paragraphStyle, value: hanging(indent: indent, marker: 22, inBox: base > 0), range: string.paragraphRange(for: line.range))
                // The indent is the paragraph's: its tabs and spaces take no room of their own.
                let dash = dashRange(in: marker, string: string)
                hide(NSRange(location: marker.location, length: dash.location - marker.location), in: storage)
                if ordered {
                    storage.addAttribute(.foregroundColor, value: quiet, range: NSRange(location: dash.location, length: NSMaxRange(marker) - dash.location))
                } else {
                    // The "-" is drawn as a dot, also on the line being written (a list keeps looking like a list).
                    // Room after the dot, as in any list.
                    storage.addAttributes([.foregroundColor: NSColor.clear, .noteDraw: "bullet:\(depth)", .kern: 7], range: dash)
                }
            case .task(let depth, let done):
                let indent = base + CGFloat(depth) * 22
                storage.addAttribute(.paragraphStyle, value: hanging(indent: indent, marker: 26, inBox: base > 0), range: string.paragraphRange(for: line.range))
                do {
                    // "- " goes; "[ ]" is drawn as a box.
                    let box = line.box ?? marker
                    hide(NSRange(location: marker.location, length: box.location - marker.location), in: storage)
                    storage.addAttributes([.foregroundColor: NSColor.clear, .noteDraw: done ? "box:done" : "box:open"], range: box)
                    // The box is a little wider than "[ ]": room after it.
                    storage.addAttribute(.kern, value: 8, range: NSRange(location: NSMaxRange(box) - 1, length: 1))
                }
            case .quote:
                storage.addAttribute(.noteDraw, value: "quote", range: string.paragraphRange(for: line.range))
                if showMarks { storage.addAttribute(.foregroundColor, value: quiet, range: marker) } else { hide(marker, in: storage) }
            default:
                break
            }
        }

        /// What a quote's line holds after its "> ": a list item, a checkbox or a heading, drawn as such inside the
        /// quote or callout.
        private func decorateQuoted(_ line: NoteMarkdown.Line, showMarks: Bool, in storage: NSTextStorage) {
            let string = storage.string as NSString
            let (prefix, inner) = NoteMarkdown.unquoted(string.substring(with: line.range))
            guard prefix > 0, !inner.isEmpty, var item = NoteMarkdown.lines(inner).first else { return }
            let shift = line.range.location + prefix
            func moved(_ range: NSRange?) -> NSRange? { range.map { NSRange(location: $0.location + shift, length: $0.length) } }
            item.range = NSRange(location: item.range.location + shift, length: item.range.length)
            item.marker = moved(item.marker)
            item.box = moved(item.box)
            switch item.kind {
            case .bullet, .task:
                if let marker = item.marker { decorateMarker(item, marker: marker, showMarks: showMarks, in: storage, base: 16) }
                if case .task(_, true) = item.kind, let marker = item.marker {
                    let words = NSRange(location: NSMaxRange(marker), length: NSMaxRange(item.range) - NSMaxRange(marker))
                    if words.length > 0 { storage.addAttributes([.foregroundColor: quiet, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: words) }
                }
            case .heading(let level):
                storage.addAttribute(.font, value: NSFont.systemFont(ofSize: level <= 2 ? 17 : 16, weight: .bold), range: item.range)
                if let marker = item.marker {
                    if showMarks { storage.addAttribute(.foregroundColor, value: quiet, range: marker) } else { hide(marker, in: storage) }
                }
            default:
                break
            }
        }

        private var tablePictures: [String: (NSImage, TableGrid)] = [:]

        /// A table as a picture: columns sized to their words and shared out when the column is too narrow for all
        /// of them (the words then wrap inside their cells), the header shaded, a hairline grid.
        func tableImage(_ source: String, width available: CGFloat, hidden: (Int, Int)? = nil) -> (NSImage, TableGrid) {
            let key = "\(theme.dark)|\(Int(available))|\(hidden.map { "\($0.0),\($0.1)" } ?? "")|" + source
            if tablePictures.count > 200 { tablePictures = [:] }
            if let known = tablePictures[key] { return known }
            let lines = source.components(separatedBy: "\n")
            var rows: [[String]] = []
            var alignments: [NSTextAlignment] = []
            for (index, line) in lines.enumerated() {
                let inner = NoteMarkdown.unquoted(line).text
                if index == 1, NoteMarkdown.isTableSeparator(inner) {
                    alignments = NoteMarkdown.tableRow(inner).map { cell in
                        let c = cell.trimmingCharacters(in: .whitespaces)
                        return c.hasPrefix(":") && c.hasSuffix(":") ? .center : c.hasSuffix(":") ? .right : .left
                    }
                    continue
                }
                if !inner.trimmingCharacters(in: .whitespaces).isEmpty { rows.append(NoteMarkdown.tableRow(inner)) }
            }
            let columns = max(1, rows.map(\.count).max() ?? 1)
            let pad: CGFloat = 10, vpad: CGFloat = 7
            let cells: [[NSAttributedString]] = rows.enumerated().map { r, row in
                (0..<columns).map { c in
                    cellText(c < row.count ? row[c] : "", header: r == 0, alignment: c < alignments.count ? alignments[c] : .left)
                }
            }
            // Each column's natural width (its longest cell on one line), then shared out if they don't all fit.
            var natural = (0..<columns).map { c in
                cells.map { ceil($0[c].size().width) }.max() ?? 0
            }.map { max(36, $0 + pad * 2 + 4) }
            if natural.reduce(0, +) > available {
                var widths = Array(repeating: CGFloat(0), count: columns)
                var open = Set(0..<columns)
                var left = available
                var settled = true
                while settled, !open.isEmpty {
                    settled = false
                    let share = left / CGFloat(open.count)
                    for c in open where natural[c] <= share {
                        widths[c] = natural[c]; left -= natural[c]; open.remove(c); settled = true
                    }
                }
                let share = left / CGFloat(max(1, open.count))
                for c in open { widths[c] = max(56, share) }
                natural = widths
            }
            let widths = natural
            let heights = cells.map { row in
                row.enumerated().map { c, text in
                    ceil(text.boundingRect(with: NSSize(width: widths[c] - pad * 2, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
                }.max() ?? 18
            }.map { $0 + vpad * 2 }
            let size = NSSize(width: ceil(widths.reduce(0, +)) + 1, height: ceil(heights.reduce(0, +)) + 1)
            let header = quiet.withAlphaComponent(0.12)
            let grid = quiet.withAlphaComponent(0.32)
            let image = NSImage(size: size, flipped: true) { _ in
                header.setFill()
                NSRect(x: 0, y: 0, width: size.width, height: heights.first ?? 0).fill()
                var y: CGFloat = 0
                for (r, row) in cells.enumerated() {
                    var x: CGFloat = 0
                    for (c, text) in row.enumerated() {
                        if let hidden, hidden == (r, c) { x += widths[c]; continue }
                        text.draw(with: NSRect(x: x + pad, y: y + vpad, width: widths[c] - pad * 2, height: heights[r] - vpad * 2),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading])
                        x += widths[c]
                    }
                    y += heights[r]
                }
                grid.setStroke()
                let path = NSBezierPath()
                path.lineWidth = 1
                y = 0.5
                for height in [0] + heights {
                    y += height
                    path.move(to: NSPoint(x: 0, y: (y - (height == 0 ? 0 : 0)).rounded(.down) + 0.5))
                    path.line(to: NSPoint(x: size.width, y: y.rounded(.down) + 0.5))
                }
                var x: CGFloat = 0
                for width in [0] + widths {
                    x += width
                    path.move(to: NSPoint(x: x.rounded(.down) + 0.5, y: 0))
                    path.line(to: NSPoint(x: x.rounded(.down) + 0.5, y: size.height))
                }
                path.stroke()
                return true
            }
            let layout = TableGrid(widths: widths, heights: heights, alignments: alignments)
            tablePictures[key] = (image, layout)
            return (image, layout)
        }

        /// A cell's Markdown as styled text: **bold**, *italic*, `code`, ~~strike~~, ==highlight==, links and
        /// [[links]] as their words, <br> as a new line.
        private func cellText(_ raw: String, header: Bool, alignment: NSTextAlignment) -> NSAttributedString {
            let font = NSFont.systemFont(ofSize: 14, weight: header ? .semibold : .regular)
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            style.alignment = alignment
            var text = raw.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression, range: nil)
            text = text.replacingOccurrences(of: #"\[\[([^\]|]*)\|([^\]]*)\]\]"#, with: "$2", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\[\[([^\]]*)\]\]"#, with: "$1", options: .regularExpression)
            text = text.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            let result = NSMutableAttributedString(string: "", attributes: [.font: font, .foregroundColor: ink, .paragraphStyle: style])
            // One pass over the marks: each kind restyles its words and drops its marks.
            let pattern = #"\*\*(.+?)\*\*|`([^`]+)`|~~(.+?)~~|==(.+?)==|(?<![*\w])\*([^*\s][^*]*?)\*(?!\*)|\$([^$]+)\$"#
            let regex = try? NSRegularExpression(pattern: pattern)
            let ns = text as NSString
            var at = 0
            let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: style]
            for match in regex?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? [] {
                if match.range.location > at {
                    result.append(NSAttributedString(string: ns.substring(with: NSRange(location: at, length: match.range.location - at)), attributes: base))
                }
                var attributes = base
                var group = 1
                while group <= 6, match.range(at: group).location == NSNotFound { group += 1 }
                let words = group <= 6 ? ns.substring(with: match.range(at: group)) : ns.substring(with: match.range)
                switch group {
                case 1: attributes[.font] = NSFont.systemFont(ofSize: 14, weight: .semibold)
                case 2: attributes[.font] = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
                        attributes[.backgroundColor] = quiet.withAlphaComponent(0.14)
                case 3: attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue; attributes[.foregroundColor] = quiet
                case 4: attributes[.backgroundColor] = NSColor.systemYellow.withAlphaComponent(theme.dark ? 0.35 : 0.4)
                case 5: attributes[.obliqueness] = 0.16
                default: attributes[.font] = NSFont(name: "Times New Roman Italic", size: 15) ?? font; attributes[.foregroundColor] = accent
                }
                result.append(NSAttributedString(string: words, attributes: attributes))
                at = NSMaxRange(match.range)
            }
            if at < ns.length { result.append(NSAttributedString(string: ns.substring(from: at), attributes: base)) }
            return result
        }

        /// Lines of a list wrap under their words, not under the bullet.
        private func hanging(indent: CGFloat, marker: CGFloat, inBox: Bool = false) -> NSParagraphStyle {
            let style = paragraph(after: inBox ? 0 : 3)
            if inBox { style.tailIndent = -12 }
            style.firstLineHeadIndent = indent
            style.headIndent = indent + marker
            // A list's indent is the paragraph's: the tabs before its bullet (hidden) must not jump to tab stops.
            style.tabStops = []
            style.defaultTabInterval = 1
            return style
        }

        private func dashRange(in marker: NSRange, string: NSString) -> NSRange {
            let text = string.substring(with: marker)
            // Any kind of space before the dash (a no-break space pasted in counts too).
            let offset = text.prefix { $0.isWhitespace }.utf16.count
            return NSRange(location: marker.location + offset, length: 1)
        }

        private func decorate(_ span: NoteMarkdown.Span, showMarks: Bool, in storage: NSTextStorage) {
            let marks = [NSRange(location: span.range.location, length: span.content.location - span.range.location),
                         NSRange(location: NSMaxRange(span.content), length: NSMaxRange(span.range) - NSMaxRange(span.content))]
            func hideMarks() {
                for mark in marks where mark.length > 0 {
                    if showMarks { storage.addAttribute(.foregroundColor, value: quiet.withAlphaComponent(0.6), range: mark) }
                    else { hide(mark, in: storage) }
                }
            }
            let content = span.content
            switch span.kind {
            case .bold:
                storage.enumerateAttribute(.font, in: content) { value, range, _ in
                    let font = (value as? NSFont) ?? bodyFont
                    storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask), range: range)
                }
                hideMarks()
            case .italic:
                storage.addAttribute(.obliqueness, value: 0.16, range: content)
                hideMarks()
            case .strike:
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
                hideMarks()
            case .highlight:
                storage.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(theme.dark ? 0.35 : 0.4), range: content)
                hideMarks()
            case .code:
                storage.addAttributes([.font: monoFont, .backgroundColor: quiet.withAlphaComponent(0.14)], range: content)
                hideMarks()
            case .math:
                // A formula among words: its picture, in the room of its hidden source, once it's made.
                let source = (storage.string as NSString).substring(with: content)
                if !showMarks, let image = NoteRenders.shared.math(source, display: false, color: ink) {
                    let size = fitted(image.size, maxHeight: 60)
                    hide(span.range, in: storage)
                    storage.addAttribute(.kern, value: size.width + 2, range: NSRange(location: NSMaxRange(span.range) - 1, length: 1))
                    storage.addAttribute(.noteImage, value: NoteImage(image: image, size: size, inline: true, kind: "math", source: span.range), range: span.range)
                    if size.height > 20, let current = storage.attribute(.paragraphStyle, at: span.range.location, effectiveRange: nil) as? NSParagraphStyle {
                        let style = current.mutableCopy() as! NSMutableParagraphStyle
                        style.minimumLineHeight = max(style.minimumLineHeight, size.height + 2)
                        let paragraph = (storage.string as NSString).paragraphRange(for: span.range)
                        storage.addAttribute(.paragraphStyle, value: style, range: paragraph)
                    }
                } else {
                    storage.addAttributes([.font: monoFont, .foregroundColor: accent], range: content)
                    hideMarks()
                }
            case .footnote:
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 11, weight: .medium), .baselineOffset: 6, .foregroundColor: accent], range: content)
                hideMarks()
            case .comment:
                storage.addAttributes([.foregroundColor: quiet.withAlphaComponent(0.65), .obliqueness: 0.12], range: span.range)
                hideMarks()
            case .tag:
                storage.addAttributes([.foregroundColor: accent, .backgroundColor: accent.withAlphaComponent(0.1)], range: span.range)
            case .url:
                if let url = URL(string: (storage.string as NSString).substring(with: span.range)) {
                    storage.addAttribute(.link, value: url, range: span.range)
                }
            case .link(let address):
                if let url = URL(string: address) ?? URL(string: address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") {
                    storage.addAttribute(.link, value: url, range: content)
                }
                hideMarks()
            case .wikilink(let target):
                let exists = library.note(named: target, from: parent.url) != nil
                storage.addAttributes([.foregroundColor: exists ? accent : quiet, .noteLink: target,
                                       .underlineStyle: NSUnderlineStyle.single.rawValue,
                                       .underlineColor: (exists ? accent : quiet).withAlphaComponent(0.35),
                                       .cursor: NSCursor.pointingHand], range: content)
                hideMarks()
            case .embed:
                // A picture inside a line of words: shown as its name (pictures on their own line are drawn).
                storage.addAttribute(.foregroundColor, value: quiet, range: span.range)
            }
        }

        /// A picture or drawing on its own line: drawn below the line, which leaves room for it; the line's text
        /// shows only while the caret is on it.
        private func embed(_ target: String, line: NoteMarkdown.Line, showMarks: Bool, in storage: NSTextStorage) {
            let string = storage.string as NSString
            let paragraphRange = string.paragraphRange(for: line.range)
            guard let file = library.attachment(named: target, from: parent.url) else {
                storage.addAttribute(.foregroundColor, value: quiet, range: line.range)
                return
            }
            func shown(_ image: NSImage, size: NSSize, link: String?, kind: String) {
                let style = paragraph(after: size.height + 14)
                storage.addAttributes([.paragraphStyle: style,
                                       .noteImage: NoteImage(image: image, size: size, inline: false, link: link, kind: kind, source: line.range)],
                                      range: paragraphRange)
                if showMarks { storage.addAttributes([.foregroundColor: quiet, .font: NSFont.systemFont(ofSize: 13)], range: line.range) }
                else { hide(line.range, in: storage) }
            }
            if file.pathExtension.lowercased() == "md" {
                let raw = string.substring(with: line.range)
                if file.lastPathComponent.lowercased().hasSuffix(".excalidraw.md") {
                    // A drawing: its picture, once made (a click opens it to draw).
                    if let image = DrawingPreviews.preview(file) {
                        shown(image, size: fitted(image.size, maxHeight: 560), link: NotesLibrary.title(of: file), kind: "drawing")
                    } else {
                        storage.addAttribute(.foregroundColor, value: quiet, range: line.range)
                    }
                    return
                }
                // Another note (or a part of it, "![[note#heading]]"): its words in a card; a click opens it.
                var section: String?
                if let hash = raw.range(of: #"#([^\]|]+)"#, options: .regularExpression) {
                    section = String(raw[hash].dropFirst()).trimmingCharacters(in: .whitespaces)
                }
                let card = noteCard(file, section: section)
                shown(card, size: card.size, link: NotesLibrary.title(of: file), kind: "note")
                return
            }
            // "![[a.png|300]]" (or "![alt|300](a.png)"): shown 300 points wide, as Obsidian does.
            let raw = string.substring(with: line.range)
            let wanted = raw.range(of: #"\|\s*(\d{2,4})(?:x\d+)?\s*(?=\]\]|\])"#, options: .regularExpression)
                .flatMap { Double(raw[$0].filter(\.isNumber).prefix(4)) }.map { CGFloat($0) }
            guard let size = view?.pictureSize(file, width: wanted) else {
                storage.addAttribute(.foregroundColor, value: quiet, range: line.range)
                return
            }
            let style = paragraph(after: size.height + 14)
            storage.addAttributes([.paragraphStyle: style, .noteDraw: "embed:" + file.path,
                                   .noteImage: NoteImage(image: NSImage(), size: size, inline: false, kind: "picture", source: line.range)],
                                  range: paragraphRange)
            if showMarks {
                storage.addAttributes([.foregroundColor: quiet, .font: NSFont.systemFont(ofSize: 13)], range: line.range)
            } else {
                hide(line.range, in: storage)
            }
        }

        private var cards: [String: NSImage] = [:]

        /// A note shown inside another: its name and first lines (or one heading's part) on a card.
        private func noteCard(_ url: URL, section: String?) -> NSImage {
            let width = max(240, (view?.columnWidth ?? 760) - 4)
            let key = "\(url.path)#\(section ?? "")|\(library.modifiedDate(url).timeIntervalSince1970)|\(Int(width))|\(theme.dark)"
            if let known = cards[key] { return known }
            var lines = library.readableLines(url)
            if let section, let text = library.read(url) {
                let headings = NoteMarkdown.headings(text)
                if let index = headings.firstIndex(where: { $0.title.caseInsensitiveCompare(section) == .orderedSame }) {
                    let start = NSMaxRange(headings[index].range)
                    let end = headings[(index + 1)...].first { $0.level <= headings[index].level }?.range.location ?? (text as NSString).length
                    let part = (text as NSString).substring(with: NSRange(location: start, length: max(0, end - start)))
                    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("asmo-section-\(abs(key.hashValue)).md")
                    if (try? part.write(to: scratch, atomically: true, encoding: .utf8)) != nil {
                        lines = library.readableLines(scratch)
                        try? FileManager.default.removeItem(at: scratch)
                    }
                }
            }
            var body = lines.prefix(10).joined(separator: "\n")
            if body.count > 700 { body = String(body.prefix(700)) + "…" } else if lines.count > 10 { body += "\n…" }
            let text = NSMutableAttributedString()
            let titleStyle = NSMutableParagraphStyle()
            titleStyle.paragraphSpacing = 8
            text.append(NSAttributedString(string: NotesLibrary.title(of: url) + (section.map { " › " + $0 } ?? "") + "\n",
                                           attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: ink,
                                                        .paragraphStyle: titleStyle]))
            let bodyStyle = NSMutableParagraphStyle()
            bodyStyle.lineSpacing = 4
            text.append(NSAttributedString(string: body.isEmpty ? String(localized: "（空笔记）") : body,
                                           attributes: [.font: NSFont.systemFont(ofSize: 13.5), .foregroundColor: ink.withAlphaComponent(0.72),
                                                        .paragraphStyle: bodyStyle]))
            let inner = width - 40
            let height = ceil(text.boundingRect(with: NSSize(width: inner, height: 2000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height) + 32
            let fill = NSColor(theme.sidebar)
            let line = NSColor(theme.line)
            let bar = accent
            let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { rect in
                let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
                fill.setFill(); shape.fill()
                line.setStroke(); shape.lineWidth = 1; shape.stroke()
                bar.withAlphaComponent(0.6).setFill()
                NSRect(x: 0, y: 8, width: 3, height: rect.height - 16).fill()
                text.draw(with: NSRect(x: 22, y: 16, width: inner, height: rect.height - 28), options: [.usesLineFragmentOrigin, .usesFontLeading])
                return true
            }
            cards[key] = image
            return image
        }

        // MARK: Editing

        func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                         range editedRange: NSRange, changeInLength delta: Int) {
            guard !styling, editedMask.contains(.editedCharacters) else { return }
            let edited = editedRange
            // Fences, $$ and the properties block change how every line after them reads: draw all again.
            let string = textStorage.string as NSString
            let paragraph = string.paragraphRange(for: NSRange(location: min(edited.location, string.length), length: 0))
            let text = string.substring(with: paragraph)
            let structural = text.contains("```") || text.contains("~~~") || text.contains("$$") || text.hasPrefix("---") || delta < -1
            // The line the marks were showing on (if it's another one, they hide there again).
            let previous = caretLine
            caretLine = paragraph
            if let undo = view?.undoManager, undo.isUndoing || undo.isRedoing, cellEdit == nil,
               let table = blocks(NoteMarkdown.lines(textStorage.string), string).values.first(where: { entry in
                   if case .table = entry.block { return NSLocationInRange(edited.location, entry.whole) || edited.location == NSMaxRange(entry.whole) }
                   return false
               })?.whole {
                // The table was written in, not the caret's line: it stays drawn.
                caretLine = nil
                undoneTable = table
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                defer { self.placeCaretBesideUndoneTable() }
                if structural { self.restyle(); return }
                self.restyle(around: NSRange(location: edited.location, length: max(edited.length, 0)))
                if let previous, previous.location != paragraph.location,
                   NSMaxRange(previous) <= (self.view?.string as NSString?)?.length ?? 0 {
                    self.restyle(around: NSRange(location: previous.location, length: 0))
                }
            }
        }

        /// Written in place: the height the whole note takes, for the page around it.
        func reportHeight() {
            guard let fits = parent.fits else { return }
            DispatchQueue.main.async { [weak self] in
                guard let view = self?.view, let layout = view.layoutManager, let container = view.textContainer else { return }
                layout.ensureLayout(for: container)
                fits(ceil(layout.usedRect(for: container).height + view.textContainerInset.height * 2 + 4))
            }
        }

        func textDidChange(_ notification: Notification) {
            guard !styling else { return }
            reportHeight()
            view?.updateSuggestions()
            scheduleSave()
            pendingOutline?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.outlineNow() }
            pendingOutline = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
        }

        /// After an undo or a redo of a table's change: the caret just below the table (or above it).
        private func placeCaretBesideUndoneTable() {
            guard let table = undoneTable, let view else { return }
            undoneTable = nil
            let length = (view.string as NSString).length
            guard NSMaxRange(table) <= length else { return }
            let caret = NoteTable.caret(beside: table, length: length) ?? NSMaxRange(table)
            view.setSelectedRange(NSRange(location: caret, length: 0))
            restyle(around: table)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !styling, let view, let storage = view.textStorage else { return }
            view.updateSuggestions()
            publishStyle()
            // An undo selecting the table it put back: the caret goes beside it once the undo is done.
            if undoneTable != nil, let undo = view.undoManager, undo.isUndoing || undo.isRedoing { return }
            guard view.engaged else { return }
            let string = storage.string as NSString
            let at = min(view.selectedRange().location, string.length)
            let line = string.paragraphRange(for: NSRange(location: at, length: 0))
            guard line != caretLine else { return }
            let old = caretLine
            caretLine = line
            if let old, NSMaxRange(old) <= string.length { restyle(around: old) }
            restyle(around: line)
        }

        private func outlineNow() {
            guard let view else { return }
            let headings = NoteMarkdown.headings(view.string)
            if parent.outline.headings != headings { parent.outline.headings = headings }
            trackHeading()
        }

        func go(to range: NSRange) {
            guard let view, NSMaxRange(range) <= view.string.utf16.count else { return }
            view.window?.makeFirstResponder(view)
            view.setSelectedRange(NSRange(location: range.location, length: 0))
            if let layout = view.layoutManager, let container = view.textContainer {
                let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                layout.ensureLayout(forGlyphRange: glyphs)
                let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
                let y = max(0, rect.minY + view.textContainerOrigin.y - 20)
                view.enclosingScrollView?.contentView.scroll(to: NSPoint(x: 0, y: y))
                view.enclosingScrollView?.reflectScrolledClipView(view.enclosingScrollView!.contentView)
            }
        }

        // Links: [[note]] opens the note (a missing one is made, as in Obsidian); addresses open in the browser.
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let url = link as? URL { NSWorkspace.shared.open(url); return true }
            return false
        }

        func openLink(_ target: String) {
            save()
            if let note = library.note(named: target, from: parent.url) { parent.open(note); return }
            let folder = parent.url.deletingLastPathComponent()
            if let made = try? library.create(in: folder, name: target) { parent.open(made) }
        }

    }
}

/// What the [[link]] suggestions show.
@MainActor
final class LinkSuggestions: ObservableObject {
    @Published var items: [(title: String, folder: String)] = []
    @Published var selected = 0
    /// Nothing matches: Return makes a link to a note of this name (made when the link is first clicked).
    @Published var creating: String?
}

struct LinkSuggestionList: View {
    @ObservedObject var model: LinkSuggestions
    let theme: PlannerTheme
    let pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.items.isEmpty, let name = model.creating {
                Text("新笔记「\(name)」 ↩︎").font(.system(size: 13)).foregroundStyle(theme.quiet)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).padding(.horizontal, 12)
            }
            ForEach(Array(model.items.enumerated()), id: \.offset) { index, item in
                Button { pick(index) } label: {
                    HStack(spacing: 8) {
                        Text(item.title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(theme.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(item.folder).font(.system(size: 11)).foregroundStyle(theme.quiet).lineLimit(1)
                    }
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(index == model.selected ? theme.accent.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(theme.sheet, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.line))
    }
}

/// The note's scroll view: its page as wide as what shows of it at any zoom; ⌘+ / ⌘- / ⌘0 zoom.
final class NoteScrollView: NSScrollView {
    /// Written in place inside another page: the wheel scrolls that page.
    var passesScroll = false

    override func tile() {
        super.tile()
        if !passesScroll { PageZoom.fitWidth(self) }
    }

    override func scrollWheel(with event: NSEvent) {
        if passesScroll, let outer = superview?.enclosingScrollView { outer.scrollWheel(with: event); return }
        super.scrollWheel(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if PageZoom.handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// The note's text view: draws bullets, boxes, quotes, code blocks and pictures; checks boxes off on a click; opens
/// [[links]]; turns pasted or dropped pictures into files in the picture folder.
final class NoteTextView: NSTextView {
    weak var coordinator: NoteEditorView.Coordinator?
    /// The box a table cell is being written in (NoteTableEditing.swift).
    var cellField: TableCellField?
    /// The writer has clicked or typed in this note (until then no line shows its marks: a note opens as a page).
    var engaged = false

    override func keyDown(with event: NSEvent) {
        engaged = true
        super.keyDown(with: event)
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        let old = selectionArea()
        var ranges = ranges
        // A list's bullet is drawn, not written: the caret never stops inside it. Coming from the words leftwards it
        // goes on to the end of the line above; from anywhere else it lands on the words.
        if ranges.count == 1, let wanted = ranges.first?.rangeValue, wanted.length == 0, !hasMarkedText(),
           let item = listItem(at: wanted.location), wanted.location < NSMaxRange(item.marker), wanted.location >= item.line.location {
            let leaving = selectedRange().length == 0 && selectedRange().location == NSMaxRange(item.marker) && item.line.location > 0
            ranges = [NSValue(range: NSRange(location: leaving ? item.line.location - 1 : NSMaxRange(item.marker), length: 0))]
        }
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        if let old { setNeedsDisplay(old) }
    }
    private var pictures: [String: NSImage] = [:]

    /// The width of the column of text (set from the window; pictures are sized to it).
    var columnWidth: CGFloat = 760
    /// The note's name above the text (scrolls with it).
    var header: NSHostingView<AnyView>?
    private var pendingRestyle: DispatchWorkItem?

    /// Return in the note's name goes on to the words: the caret at the start of the body (after any front matter),
    /// as in any notes app. Asked for once the name is saved: a rename opens the note again in a new view, which
    /// the page's controller then holds.
    static func enterBody(_ controller: PageController) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard let note = controller.textView as? NoteTextView, let window = note.window else { return }
            window.makeFirstResponder(note)
            let lines = NoteMarkdown.lines(note.string)
            let start = lines.first { if case .frontmatter = $0.kind { return false }; return true }?.range.location ?? 0
            note.setSelectedRange(NSRange(location: min(start, (note.string as NSString).length), length: 0))
            note.scrollRangeToVisible(note.selectedRange())
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutColumn()
    }

    /// A column of comfortable width, centred in the window, with the name above it; pictures are sized to the
    /// column, so a new width draws them again.
    /// Written in place inside another page: the text fills the width it is given.
    var embedded = false

    /// Its own undo history: written in place inside the days, ⌘Z otherwise went on up to the days' page and
    /// undid what was written there.
    private let ownUndo = UndoManager()
    override var undoManager: UndoManager? { embedded ? ownUndo : super.undoManager }

    @objc func undo(_ sender: Any?) {
        if let undo = undoManager, undo.canUndo { undo.undo() } else { NSSound.beep() }
    }

    @objc func redo(_ sender: Any?) {
        if let undo = undoManager, undo.canRedo { undo.redo() } else { NSSound.beep() }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) { return undoManager?.canUndo ?? false }
        if item.action == #selector(redo(_:)) { return undoManager?.canRedo ?? false }
        return super.validateUserInterfaceItem(item)
    }

    func layoutColumn() {
        let width = enclosingScrollView?.contentView.bounds.width ?? bounds.width
        guard width > 100 else { return }
        if embedded {
            if abs(textContainerInset.width - 2) > 0.5 || abs(textContainerInset.height - 4) > 0.5 {
                textContainerInset = NSSize(width: 2, height: 4)
            }
            if abs(columnWidth - (width - 4)) > 1 {
                columnWidth = width - 4
                pendingRestyle?.cancel()
                let work = DispatchWorkItem { [weak self] in self?.coordinator?.restyle(); self?.coordinator?.reportHeight() }
                pendingRestyle = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
            }
            return
        }
        let column = max(200, min(760, width - 96))
        let side = max(48, (width - column) / 2)
        var top: CGFloat = 28
        if let header {
            let height = max(44, header.fittingSize.height)
            let frame = NSRect(x: side, y: 34, width: column, height: height)
            if header.frame != frame { header.frame = frame }
            top = 34 + height + 22
        }
        if abs(textContainerInset.width - side) > 0.5 || abs(textContainerInset.height - top) > 0.5 {
            textContainerInset = NSSize(width: side, height: top)
        }
        if abs(columnWidth - column) > 1 {
            columnWidth = column
            pendingRestyle?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.coordinator?.restyle() }
            pendingRestyle = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    /// Makes the selected lines a heading of `level` (0: plain text again), as the style menu does.
    func setHeading(_ level: Int) {
        let text = string as NSString
        let selection = selectedRange()
        let covered = text.paragraphRange(for: selection)
        let block = text.substring(with: covered)
        var lines = block.components(separatedBy: "\n")
        let trailing = block.hasSuffix("\n")
        if trailing { lines.removeLast() }
        let prefix = level > 0 ? String(repeating: "#", count: level) + " " : ""
        var firstDelta = 0
        let changed = lines.enumerated().map { index, line -> String in
            guard lines.count == 1 || !line.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
            let rest = line.replacingOccurrences(of: #"^\s*(#{1,6}\s+|[-*+]\s+(\[[ xX]\]\s+)?|\d{1,3}[.)]\s+|>\s?)"#, with: "",
                                                 options: .regularExpression)
            let result = prefix + rest
            if index == 0 { firstDelta = (result as NSString).length - (line as NSString).length }
            return result
        }
        let replacement = changed.joined(separator: "\n") + (trailing ? "\n" : "")
        guard replacement != block, shouldChangeText(in: covered, replacementString: replacement) else { return }
        textStorage?.replaceCharacters(in: covered, with: replacement)
        didChangeText()
        if lines.count == 1 {
            setSelectedRange(NSRange(location: max(covered.location, selection.location + firstDelta), length: selection.length))
        } else {
            setSelectedRange(NSRange(location: covered.location, length: (replacement as NSString).length - (trailing ? 1 : 0)))
        }
    }

    /// Puts text where the caret is, on lines of its own (a table, a formula block), and the caret at `caret`
    /// characters into it.
    func insertBlock(_ block: String, caret: Int) {
        let text = string as NSString
        let at = selectedRange().location
        let startsLine = at == 0 || text.character(at: at - 1) == 10
        let lead = startsLine ? "" : "\n"
        let endsLine = at >= text.length || text.character(at: at) == 10
        let insertion = lead + block + (endsLine ? "" : "\n")
        insertText(insertion, replacementRange: selectedRange())
        setSelectedRange(NSRange(location: at + (lead as NSString).length + caret, length: 0))
    }

    /// The size a picture is shown at: its own, no wider than the column, no taller than 520.
    func pictureSize(_ file: URL, width wanted: CGFloat? = nil) -> NSSize? {
        guard let image = picture(file) else { return nil }
        let width = min(wanted ?? .greatestFiniteMagnitude, max(200, columnWidth - 4))
        var size = image.size
        if size.width > width { size = NSSize(width: width, height: size.height * width / size.width) }
        if wanted == nil, size.height > 520 { size = NSSize(width: size.width * 520 / size.height, height: 520) }
        return size
    }

    func picture(_ file: URL) -> NSImage? {
        if let known = pictures[file.path] { return known }
        guard let image = NSImage(contentsOf: file), image.size.width > 0 else { return nil }
        pictures[file.path] = image
        return image
    }

    /// Where pictures that open a note were drawn (a click there opens it).
    var linkedPictures: [String: NSRect] = [:]
    /// Where pictures that stand for source (tables) were drawn, by where their source starts (a click writes it).
    var editablePictures: [Int: NSRect] = [:]
    /// Every picture drawn (pictures, diagrams, formulas, tables, drawings), by where its text starts: what a
    /// double-click opens and the menu acts on.
    var drawn: [Int: DrawnPicture] = [:]

    struct DrawnPicture {
        var rect: NSRect
        var image: NSImage
        var file: URL?
        var kind: String
        var source: NSRange?
        var grid: TableGrid?
    }

    /// The small bar over the picture under the pointer (view large, copy, edit the source, more).
    var hoverBar: NSView?
    var hoverKey: Int?
    private var hoverTracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverTracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let point = convert(event.locationInWindow, from: nil)
        if let hit = picture(at: point), hit.picture.kind != "note" {
            if hit.key != hoverKey { showHoverBar(for: hit.key) }
        } else if let bar = hoverBar, !bar.frame.insetBy(dx: -6, dy: -6).contains(point) {
            hideHoverBar()
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hideHoverBar()
    }

    func picture(at point: NSPoint) -> (key: Int, picture: DrawnPicture)? {
        drawn.first { $0.value.rect.contains(point) }.map { ($0.key, $0.value) }
    }

    /// Summaries (摘要) are drawn as a quiet lede, not a coloured box.
    static func isLede(_ type: String) -> Bool { ["abstract", "summary", "tldr"].contains(type.lowercased()) }

    /// A callout's colour, by its kind (as Obsidian colours them).
    static func calloutColour(_ type: String) -> NSColor {
        switch type {
        case "tip", "hint", "important", "success", "check", "done": return .systemGreen
        case "question", "help", "faq", "warning", "caution", "attention": return .systemOrange
        case "failure", "fail", "missing", "danger", "error", "bug": return .systemRed
        case "example": return .systemPurple
        case "quote", "cite": return .systemGray
        case "abstract", "summary", "tldr": return .systemTeal
        default: return .systemBlue
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let layout = layoutManager, let container = textContainer, let storage = textStorage, storage.length > 0 else { return }
        let origin = textContainerOrigin
        let visible = rect.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: 0, dy: -600)
        let glyphs = layout.glyphRange(forBoundingRectWithoutAdditionalLayout: visible, in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let quiet = coordinator?.quiet ?? .secondaryLabelColor
        let accent = coordinator?.accent ?? .controlAccentColor
        let left = origin.x, width = container.size.width
        /// Each line of a run, in view coordinates.
        func fragments(_ glyphRange: NSRange, _ body: @escaping (NSRect, NSRect) -> Void) {
            layout.enumerateLineFragments(forGlyphRange: glyphRange) { line, used, _, _, _ in
                body(line.offsetBy(dx: origin.x, dy: origin.y), used.offsetBy(dx: origin.x, dy: origin.y))
            }
        }
        // A line is shaded once, however many runs of text it holds (a callout's line with a bullet in it).
        var shaded = Set<CGFloat>()
        storage.enumerateAttribute(.noteDraw, in: characters) { value, range, _ in
            guard let kind = value as? String else { return }
            let glyphRange = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }
            let line = layout.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
            let used = layout.lineFragmentUsedRect(forGlyphAt: glyphRange.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
            let glyph = layout.boundingRect(forGlyphRange: NSRange(location: glyphRange.location, length: 1), in: container)
                .offsetBy(dx: origin.x, dy: origin.y)
            // The middle of the words' small letters on this line (spacing after a paragraph makes its line taller
            // below, so the middle of the line sits too low on every line but the last).
            let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont ?? NSFont.systemFont(ofSize: 16)
            let words = line.minY + layout.location(forGlyphAt: glyphRange.location).y - font.xHeight / 2
            switch kind {
            case "code", "front":
                // One block behind the lines.
                (kind == "code" ? quiet.withAlphaComponent(0.1) : quiet.withAlphaComponent(0.07)).setFill()
                fragments(glyphRange) { line, _ in
                    guard shaded.insert(line.minY).inserted else { return }
                    NSRect(x: left - 4, y: line.minY, width: width + 8, height: line.height).intersection(rect).fill()
                }
            case let value where value.hasPrefix("callout:"):
                // Callouts are typography only (a quiet bold title over the lines): no box, no colour bar.
                break
            case "quote":
                let lastGlyph = layout.glyphRange(forCharacterRange: NSRange(location: NSMaxRange(range) - 1, length: 1), actualCharacterRange: nil)
                let bottom = layout.lineFragmentUsedRect(forGlyphAt: lastGlyph.location, effectiveRange: nil).maxY + origin.y
                accent.withAlphaComponent(0.45).setFill()
                NSRect(x: left + 2, y: used.minY + 2, width: 3, height: max(10, bottom - used.minY - 4)).fill()
            case "rule":
                quiet.withAlphaComponent(0.35).setFill()
                NSRect(x: left, y: used.midY.rounded(), width: width, height: 1).fill()
            case let value where value.hasPrefix("trow:"):
                // A table row: its cells' lines, the header shaded.
                let parts = value.split(separator: ":")
                guard parts.count == 3 else { return }
                let edges = parts[2].split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
                let total = edges.reduce(0, +)
                let row = NSRect(x: left, y: line.minY, width: total, height: line.height)
                if parts[1] == "h" { quiet.withAlphaComponent(0.1).setFill(); row.fill() }
                quiet.withAlphaComponent(0.3).setStroke()
                let path = NSBezierPath(rect: row.insetBy(dx: 0.5, dy: 0.5))
                var x = left
                for edge in edges.dropLast() {
                    x += edge
                    path.move(to: NSPoint(x: x.rounded() + 0.5, y: row.minY))
                    path.line(to: NSPoint(x: x.rounded() + 0.5, y: row.maxY))
                }
                path.lineWidth = 1
                path.stroke()
            case let value where value.hasPrefix("bullet:"):
                let depth = Int(value.dropFirst(7)) ?? 0
                let size: CGFloat = depth == 0 ? 6 : 5
                let dot = NSRect(x: glyph.midX - size / 2, y: words - size / 2, width: size, height: size)
                accent.withAlphaComponent(0.85).set()
                let path = depth % 2 == 1 ? NSBezierPath(ovalIn: dot.insetBy(dx: 0.5, dy: 0.5)) : NSBezierPath(ovalIn: dot)
                if depth % 2 == 1 { path.lineWidth = 1.2; path.stroke() } else { path.fill() }
            case let value where value.hasPrefix("box:"):
                let done = value == "box:done"
                let box = NSRect(x: glyph.minX + 1, y: words - 7.5, width: 15, height: 15)
                let path = NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5)
                if done {
                    accent.setFill(); path.fill()
                    let tick = NSBezierPath()
                    tick.move(to: NSPoint(x: box.minX + 3.5, y: box.midY))
                    tick.line(to: NSPoint(x: box.minX + 6.5, y: box.maxY - 4))
                    tick.line(to: NSPoint(x: box.maxX - 3.5, y: box.minY + 4))
                    tick.lineWidth = 1.8
                    NSColor.white.setStroke(); tick.stroke()
                } else {
                    quiet.setStroke(); path.lineWidth = 1.3; path.stroke()
                }
            case let value where value.hasPrefix("embed:"):
                let file = URL(fileURLWithPath: String(value.dropFirst(6)))
                guard let image = picture(file) else { return }
                let size = (storage.attribute(.noteImage, at: range.location, effectiveRange: nil) as? NoteImage)?.size ?? pictureSize(file) ?? image.size
                let frame = NSRect(x: left, y: used.maxY + 6, width: size.width, height: size.height)
                drawn[range.location] = DrawnPicture(rect: frame, image: image, file: file, kind: "picture",
                                                     source: (storage.attribute(.noteImage, at: range.location, effectiveRange: nil) as? NoteImage)?.source)
                guard frame.intersects(rect) else { return }
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6).addClip()
                image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
                NSGraphicsContext.restoreGraphicsState()
            default:
                break
            }
        }
        // Formulas, diagrams, drawings and notes shown in the note.
        storage.enumerateAttribute(.noteImage, in: characters) { value, range, _ in
            guard let picture = value as? NoteImage, picture.kind != "picture" else { return }
            let glyphRange = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }
            let used = layout.lineFragmentUsedRect(forGlyphAt: glyphRange.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
            var frame: NSRect
            if picture.inline {
                let glyph = layout.boundingRect(forGlyphRange: NSRange(location: glyphRange.location, length: 1), in: container)
                    .offsetBy(dx: origin.x, dy: origin.y)
                let baseline = layout.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil).minY + origin.y
                    + layout.location(forGlyphAt: glyphRange.location).y
                frame = NSRect(x: glyph.minX + 1, y: baseline - 5.5 - picture.size.height / 2, width: picture.size.width, height: picture.size.height)
            } else {
                let x = picture.centered ? left + (width - picture.size.width) / 2 : left + picture.indent
                frame = NSRect(x: x, y: used.maxY + 6, width: picture.size.width, height: picture.size.height)
            }
            if let link = picture.link { linkedPictures[link] = frame }
            if let at = picture.editAt { editablePictures[at] = frame }
            drawn[range.location] = DrawnPicture(rect: frame, image: picture.image,
                                                 file: picture.link.flatMap { coordinator?.library.note(named: $0) },
                                                 kind: picture.kind, source: picture.source, grid: picture.grid)
            guard frame.intersects(rect) else { return }
            NSGraphicsContext.saveGraphicsState()
            if picture.panel {
                let card = NSBezierPath(roundedRect: frame, xRadius: 8, yRadius: 8)
                PictureLook.paper.setFill(); card.fill()
                card.addClip()
            }
            picture.image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                               hints: [.interpolation: NSImageInterpolation.high])
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    // Clicks: a box checks off; a [[link]] opens (⌘-click too, like Obsidian).
    override func mouseDown(with event: NSEvent) {
        engaged = true
        let clicked = convert(event.locationInWindow, from: nil)
        // A click on a picture, a diagram or a formula opens it large, in place (the caret stays out of its source).
        if let hit = picture(at: clicked), ["picture", "mermaid", "math"].contains(hit.picture.kind),
           !(hoverBar?.frame.contains(clicked) ?? false) {
            openLightbox(hit.key)
            return
        }
        // A click on a table's cell: written in where it is, the table staying a table.
        if let hit = picture(at: clicked), hit.picture.kind == "table", !(hoverBar?.frame.contains(clicked) ?? false),
           let grid = hit.picture.grid, let start = hit.picture.source?.location,
           let cell = grid.at(NSPoint(x: clicked.x - hit.picture.rect.minX, y: clicked.y - hit.picture.rect.minY)) {
            coordinator?.editCell(table: start, row: cell.row, column: cell.column)
            return
        }
        // Anywhere else: the writing in a table's cell is done.
        if cellField != nil { coordinator?.finishCell(caret: nil) }
        if let link = linkedPictures.first(where: { $0.value.contains(clicked) })?.key {
            coordinator?.openLink(link)
            return
        }
        // A click on a table: its source, to write in (drawn again as a table once the caret leaves it).
        if let at = editablePictures.first(where: { $0.value.contains(clicked) })?.key, at <= string.utf16.count {
            window?.makeFirstResponder(self)
            setSelectedRange(NSRange(location: at, length: 0))
            return
        }
        guard let storage = textStorage, storage.length > 0, let layout = layoutManager, let container = textContainer else {
            super.mouseDown(with: event); return
        }
        var point = convert(event.locationInWindow, from: nil)
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        let glyph = layout.glyphIndex(for: point, in: container)
        let index = layout.characterIndexForGlyph(at: glyph)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        if index < storage.length, rect.insetBy(dx: -4, dy: -4).contains(point) {
            if let kind = storage.attribute(.noteDraw, at: index, effectiveRange: nil) as? String, kind.hasPrefix("box:") {
                toggleBox(at: index)
                return
            }
            if let target = storage.attribute(.noteLink, at: index, effectiveRange: nil) as? String {
                coordinator?.openLink(target)
                return
            }
        }
        super.mouseDown(with: event)
    }

    private func toggleBox(at index: Int) {
        guard let storage = textStorage else { return }
        let string = storage.string as NSString
        var range = NSRange()
        _ = storage.attribute(.noteDraw, at: index, longestEffectiveRange: &range, in: string.paragraphRange(for: NSRange(location: index, length: 0)))
        // The "[ ]" / "[x]": the middle character changes.
        let mark = NSRange(location: range.location + 1, length: 1)
        guard NSMaxRange(mark) <= string.length else { return }
        let next = string.substring(with: mark) == " " ? "x" : " "
        if shouldChangeText(in: mark, replacementString: next) {
            storage.replaceCharacters(in: mark, with: next)
            didChangeText()
        }
    }

    override func resetCursorRects() {
        super.resetCursorRects()
    }

    // MARK: [[ link suggestions

    /// The list of notes under the caret while a [[link]] is being written (nil: not showing).
    private var suggestions: NSPanel?
    private var suggestionModel = LinkSuggestions()

    /// "[[" also writes "]]" after the caret, and the suggestions open.
    override func insertText(_ string: Any, replacementRange: NSRange) {
        super.insertText(string, replacementRange: replacementRange)
        guard let typed = string as? String, typed == "[" else { return }
        let at = selectedRange().location
        let text = self.string as NSString
        if at >= 2, text.substring(with: NSRange(location: at - 2, length: 2)) == "[[",
           at >= text.length || text.substring(with: NSRange(location: at, length: 1)) != "]" {
            super.insertText("]]", replacementRange: NSRange(location: at, length: 0))
            setSelectedRange(NSRange(location: at, length: 0))
        }
    }

    /// Where the link being written starts (after "[["), when the caret is inside one on this line.
    private var linkBeingWritten: NSRange? {
        let text = string as NSString
        let at = selectedRange().location
        guard selectedRange().length == 0, at <= text.length else { return nil }
        let lineStart = text.paragraphRange(for: NSRange(location: min(at, text.length), length: 0)).location
        let before = text.substring(with: NSRange(location: lineStart, length: at - lineStart))
        guard let open = before.range(of: "[[", options: .backwards) else { return nil }
        let start = lineStart + before.utf16.distance(from: before.utf16.startIndex, to: open.upperBound.samePosition(in: before.utf16)!)
        let typed = text.substring(with: NSRange(location: start, length: at - start))
        guard !typed.contains("]"), !typed.contains("|"), !typed.contains("#") else { return nil }
        return NSRange(location: start, length: at - start)
    }

    /// Shows, updates or hides the suggestions (after every change and caret move).
    func updateSuggestions() {
        guard hasMarkedText() == false || suggestions != nil else { return }
        guard let range = linkBeingWritten, let library = coordinator?.library, window != nil else { hideSuggestions(); return }
        let typed = (string as NSString).substring(with: range)
        let found = library.named(typed).prefix(8).map { (title: NotesLibrary.title(of: $0), folder: (library.path(of: $0) as NSString).deletingLastPathComponent) }
        suggestionModel.items = Array(found)
        suggestionModel.selected = min(suggestionModel.selected, max(0, found.count - 1))
        suggestionModel.creating = found.isEmpty ? typed : nil
        guard !found.isEmpty || !typed.isEmpty else { hideSuggestions(); return }
        let panel = suggestions ?? makeSuggestions()
        var caret = firstRect(forCharacterRange: NSRange(location: selectedRange().location, length: 0), actualRange: nil)
        if caret == .zero { caret = window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }
        let height = CGFloat(max(1, found.count)) * 32 + 12
        panel.setFrame(NSRect(x: caret.minX - 8, y: caret.minY - height - 6, width: 300, height: height), display: true)
        if panel.parent == nil { window?.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    private func makeSuggestions() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 120), styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        panel.contentView = NSHostingView(rootView: LinkSuggestionList(model: suggestionModel, theme: PlannerTheme(dark: dark)) { [weak self] index in
            self?.suggestionModel.selected = index
            self?.acceptSuggestion()
        }.inAppLanguage())
        suggestions = panel
        return panel
    }

    func hideSuggestions() {
        guard let panel = suggestions else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        suggestions = nil
        suggestionModel.selected = 0
    }

    private func acceptSuggestion() {
        guard let range = linkBeingWritten else { hideSuggestions(); return }
        let title = suggestionModel.items.indices.contains(suggestionModel.selected)
            ? suggestionModel.items[suggestionModel.selected].title : (string as NSString).substring(with: range)
        hideSuggestions()
        insertText(title, replacementRange: range)
        // Past the closing brackets.
        let at = selectedRange().location
        let text = string as NSString
        if at + 2 <= text.length, text.substring(with: NSRange(location: at, length: 2)) == "]]" {
            setSelectedRange(NSRange(location: at + 2, length: 0))
        }
    }

    override func doCommand(by selector: Selector) {
        if suggestions != nil {
            switch selector {
            case #selector(moveDown(_:)):
                suggestionModel.selected = min(suggestionModel.selected + 1, max(0, suggestionModel.items.count - 1)); return
            case #selector(moveUp(_:)):
                suggestionModel.selected = max(suggestionModel.selected - 1, 0); return
            case #selector(insertNewline(_:)), #selector(insertTab(_:)):
                acceptSuggestion(); return
            case #selector(cancelOperation(_:)):
                hideSuggestions(); return
            default: break
            }
        }
        // Written in place: esc is done.
        if embedded, selector == #selector(cancelOperation(_:)), let leave = coordinator?.parent.leave {
            leave(); return
        }
        super.doCommand(by: selector)
    }

    override func resignFirstResponder() -> Bool {
        hideSuggestions()
        let ok = super.resignFirstResponder()
        // Written in place: a click anywhere outside it (the days, another day, the sidebar's search) is done. Not
        // when the cursor only went into a table's cell (the window going to the back keeps it).
        if ok, embedded {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                if let inner = window.firstResponder as? NSView, inner.isDescendant(of: self) { return }
                if window.firstResponder === self { return }
                self.coordinator?.parent.leave?()
            }
        }
        return ok
    }

    override func insertNewline(_ sender: Any?) {
        let text = string as NSString
        let at = selectedRange().location
        let line = text.paragraphRange(for: NSRange(location: min(at, text.length), length: 0))
        let content = text.substring(with: line).trimmingCharacters(in: .newlines)
        if let match = content.range(of: #"^(\s*)([-*+]|\d{1,3}[.)])(\s+)(\[[ xX]\]\s+)?"#, options: .regularExpression) {
            let marker = String(content[match])
            if content.count == marker.count, let item = listItem(at: at), let count = outdent(item) {
                // An empty item nested under another: it steps back out a level.
                edit([(NSRange(location: item.line.location, length: count), "")])
                return
            }
            if content.count == marker.count {
                // An empty item: the list ends here.
                if shouldChangeText(in: NSRange(location: line.location, length: (content as NSString).length), replacementString: "") {
                    textStorage?.replaceCharacters(in: NSRange(location: line.location, length: (content as NSString).length), with: "")
                    didChangeText()
                }
                return
            }
            var next = marker.replacingOccurrences(of: #"\[[xX]\]"#, with: "[ ]", options: .regularExpression)
            if let number = marker.range(of: #"\d{1,3}"#, options: .regularExpression), let value = Int(marker[number]) {
                next = marker.replacingCharacters(in: number, with: String(value + 1))
            }
            super.insertText("\n" + next, replacementRange: selectedRange())
            return
        }
        super.insertNewline(sender)
    }

    // MARK: Lists, as in any notes app

    /// The list item (bullet, numbered or checkbox) on the line holding `location`: the line, its "- " / "1. " /
    /// "- [ ] " marker and how much it is indented. Nil outside a list, and inside code, math or front matter.
    func listItem(at location: Int) -> (line: NSRange, marker: NSRange, indent: Int)? {
        let text = string as NSString
        let paragraph = text.paragraphRange(for: NSRange(location: min(location, text.length), length: 0))
        let raw = text.substring(with: paragraph)
        guard raw.range(of: #"^\s*([-*+]|\d{1,3}[.)])[ \t]"#, options: .regularExpression) != nil else { return nil }
        guard let line = NoteMarkdown.lines(string).first(where: { NSLocationInRange(paragraph.location, NSRange(location: $0.range.location, length: max($0.range.length, 1))) || $0.range.location == paragraph.location }),
              let marker = line.marker else { return nil }
        switch line.kind {
        case .bullet, .task:
            let indent = (text.substring(with: marker) as NSString).range(of: #"^\s*"#, options: .regularExpression).length
            return (line.range, marker, indent)
        default: return nil
        }
    }

    /// The lines a Tab acts on: every list line the selection touches.
    private func selectedListLines() -> [(line: NSRange, marker: NSRange, indent: Int)] {
        let text = string as NSString
        let selection = selectedRange()
        var items: [(line: NSRange, marker: NSRange, indent: Int)] = []
        var at = text.paragraphRange(for: NSRange(location: min(selection.location, text.length), length: 0)).location
        let end = NSMaxRange(selection)
        repeat {
            let paragraph = text.paragraphRange(for: NSRange(location: at, length: 0))
            if let item = listItem(at: at) { items.append(item) }
            if NSMaxRange(paragraph) <= at { break }
            at = NSMaxRange(paragraph)
        } while at < end && at < text.length
        return items
    }

    /// Changes the text at several places as one undo step, keeping the selection on the same words.
    private func edit(_ changes: [(NSRange, String)]) {
        guard !changes.isEmpty, let storage = textStorage else { return }
        let ordered = changes.sorted { $0.0.location > $1.0.location }
        guard shouldChangeText(inRanges: ordered.map { NSValue(range: $0.0) }, replacementStrings: ordered.map(\.1)) else { return }
        var selection = selectedRange()
        storage.beginEditing()
        for (range, text) in ordered {
            storage.replaceCharacters(in: range, with: text)
            let delta = (text as NSString).length - range.length
            if range.location < selection.location { selection.location = max(range.location, selection.location + delta) }
            else if range.location < NSMaxRange(selection) { selection.length = max(0, selection.length + delta) }
        }
        storage.endEditing()
        didChangeText()
        setSelectedRange(NSRange(location: min(selection.location, storage.length), length: min(selection.length, storage.length - min(selection.location, storage.length))))
    }

    /// Tab on a list line nests it one step under the line above (wherever the caret is in it); ⇧Tab brings it back.
    override func insertTab(_ sender: Any?) {
        let items = selectedListLines()
        guard !items.isEmpty else { return super.insertTab(sender) }
        edit(items.map { (NSRange(location: $0.line.location, length: 0), "\t") })
    }

    override func insertBacktab(_ sender: Any?) {
        let items = selectedListLines()
        guard !items.isEmpty else { return super.insertBacktab(sender) }
        edit(items.compactMap { item in
            outdent(item).map { (NSRange(location: item.line.location, length: $0), "") }
        })
    }

    /// How many characters of indent one step back takes off: a tab, or up to four spaces.
    private func outdent(_ item: (line: NSRange, marker: NSRange, indent: Int)) -> Int? {
        guard item.indent > 0 else { return nil }
        let text = string as NSString
        if text.character(at: item.line.location) == 9 { return 1 }
        var count = 0
        while count < min(4, item.indent), text.character(at: item.line.location + count) == 32 { count += 1 }
        return count > 0 ? count : 1
    }

    /// Backspace just after a list item's bullet: a nested item steps back out; one at the left edge becomes a
    /// plain line (the bullet goes, the words stay), as in any notes app.
    override func deleteBackward(_ sender: Any?) {
        let selection = selectedRange()
        if selection.length == 0, hasMarkedText() == false, let item = listItem(at: selection.location),
           selection.location == NSMaxRange(item.marker) {
            if let count = outdent(item) {
                edit([(NSRange(location: item.line.location, length: count), "")])
            } else {
                edit([(item.marker, "")])
                setSelectedRange(NSRange(location: item.marker.location, length: 0))
            }
            return
        }
        super.deleteBackward(sender)
    }

    // Pictures pasted or dropped become files in the picture folder, linked as ![[name]] on their own line.
    override func paste(_ sender: Any?) {
        if insertPictures(from: .general) { return }
        if let outline = NSPasteboard.general.string(forType: .asmoOutline) { pasteOutline(outline); return }
        pasteAsPlainText(sender)
    }

    /// Lines copied from the days come in as the list they were (bullets, nesting), under the line being written:
    /// on an empty item they take its place at its depth, anywhere else they follow the line, one level in from it
    /// only when they already were.
    func pasteOutline(_ outline: String) {
        let text = string as NSString
        let caret = selectedRange()
        let line = text.paragraphRange(for: NSRange(location: caret.location, length: 0))
        let content = text.substring(with: line).trimmingCharacters(in: .newlines)
        let indent = String(content.prefix { $0 == "\t" || $0 == " " })
        let rest = String(content.dropFirst(indent.count))
        let emptyItem = rest.range(of: #"^(([-*+]|\d{1,3}[.)])\s*)?$"#, options: .regularExpression) != nil
        let lines = outline.components(separatedBy: "\n").map { indent + $0 }.joined(separator: "\n")
        if caret.length > 0 {
            insertText(String(lines.dropFirst(indent.count)), replacementRange: caret)
        } else if emptyItem {
            insertText(lines, replacementRange: NSRange(location: line.location, length: (content as NSString).length))
        } else {
            insertText("\n" + lines, replacementRange: NSRange(location: line.location + (content as NSString).length, length: 0))
        }
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        if (sender.draggingSource as? NSTextView) !== self {
            let point = convert(sender.draggingLocation, from: nil)
            setSelectedRange(NSRange(location: characterIndexForInsertion(at: point), length: 0))
            if insertPictures(from: sender.draggingPasteboard) { return true }
        }
        return super.performDragOperation(sender)
    }

    private func insertPictures(from board: NSPasteboard) -> Bool {
        guard let library = coordinator?.library else { return false }
        var names: [String] = []
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            for file in files where UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true {
                if let data = try? Data(contentsOf: file), let name = try? library.savePicture(data, ext: file.pathExtension.lowercased()) {
                    names.append(name)
                }
            }
        } else if let data = board.data(forType: .png) {
            if let name = try? library.savePicture(data, ext: "png") { names.append(name) }
        } else if let tiff = board.data(forType: .tiff), let image = NSBitmapImageRep(data: tiff),
                  let png = image.representation(using: .png, properties: [:]) {
            if let name = try? library.savePicture(png, ext: "png") { names.append(name) }
        }
        guard !names.isEmpty else { return false }
        let text = string as NSString
        let at = selectedRange().location
        let startsLine = at == 0 || text.character(at: at - 1) == 10
        let insertion = (startsLine ? "" : "\n") + names.map { "![[\($0)]]" }.joined(separator: "\n") + "\n"
        insertText(insertion, replacementRange: selectedRange())
        return true
    }

    // MARK: Formatting (the toolbar): Markdown marks around the selection, or at the start of the lines.

    func wrap(_ mark: String) {
        let range = selectedRange()
        let text = string as NSString
        let selected = text.substring(with: range)
        let length = (mark as NSString).length
        // Already wrapped: unwrap.
        if range.location >= length, NSMaxRange(range) + length <= text.length,
           text.substring(with: NSRange(location: range.location - length, length: length)) == mark,
           text.substring(with: NSRange(location: NSMaxRange(range), length: length)) == mark {
            let outer = NSRange(location: range.location - length, length: range.length + length * 2)
            if shouldChangeText(in: outer, replacementString: selected) {
                textStorage?.replaceCharacters(in: outer, with: selected)
                didChangeText()
                setSelectedRange(NSRange(location: outer.location, length: range.length))
            }
            return
        }
        let replacement = mark + selected + mark
        if shouldChangeText(in: range, replacementString: replacement) {
            textStorage?.replaceCharacters(in: range, with: replacement)
            didChangeText()
            setSelectedRange(NSRange(location: range.location + length, length: range.length))
        }
    }

    /// Puts `prefix` ("# ", "- ", "- [ ] ") at the start of each selected line, or takes it off.
    func linePrefix(_ prefix: String) {
        let text = string as NSString
        let covered = text.paragraphRange(for: selectedRange())
        let block = text.substring(with: covered)
        var lines = block.components(separatedBy: "\n")
        let trailing = block.hasSuffix("\n")
        if trailing { lines.removeLast() }
        let pattern = #"^(\s*)(#{1,6} |- \[[ xX]\] |[-*+] |\d{1,3}[.)] )?"#
        let allHave = lines.allSatisfy { $0.range(of: "^\\s*" + NSRegularExpression.escapedPattern(for: prefix), options: .regularExpression) != nil }
        let changed = lines.map { line -> String in
            guard let match = line.range(of: pattern, options: .regularExpression) else { return line }
            let indent = String(line[match].prefix { $0 == " " || $0 == "\t" })
            let rest = String(line[match.upperBound...])
            return allHave ? indent + rest : indent + prefix + rest
        }
        let replacement = changed.joined(separator: "\n") + (trailing ? "\n" : "")
        if shouldChangeText(in: covered, replacementString: replacement) {
            textStorage?.replaceCharacters(in: covered, with: replacement)
            didChangeText()
            setSelectedRange(NSRange(location: covered.location + (replacement as NSString).length - (trailing ? 1 : 0), length: 0))
        }
    }

    func insertLink() {
        let range = selectedRange()
        let selected = (string as NSString).substring(with: range)
        let copied = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let address = copied.hasPrefix("http") ? copied : "https://"
        let replacement = "[\(selected.isEmpty ? String(localized: "链接") : selected)](\(address))"
        if shouldChangeText(in: range, replacementString: replacement) {
            textStorage?.replaceCharacters(in: range, with: replacement)
            didChangeText()
        }
    }

    func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let board = NSPasteboard(name: NSPasteboard.Name("asmo-note-pictures"))
        board.clearContents()
        board.writeObjects(panel.urls as [NSURL])
        _ = insertPictures(from: board)
    }
}
#endif
