#if os(macOS)
import AppKit

/// A table cell being written in: the table (by where its source starts), the row (0: the header) and the column.
struct CellEdit: Equatable {
    var table: Int
    var row: Int
    var column: Int
}

// MARK: Writing in a table's cells, the table staying drawn as one

// A click on a cell opens a box over it holding the cell's words (as written: **bold** shows its marks while
// it's being written). What's typed goes into the Markdown at once, and the table is drawn again around the box.
// Tab / ⇧Tab go to the next / previous cell (Tab in the last cell adds a row), ↩ goes down, ↑ ↓ move between
// rows, ← → at a cell's edge go to the cell beside it, ⇧↩ starts a new line in the cell (<br>), Esc leaves.
// All the writing in one table is one undo.

extension NoteEditorView.Coordinator {
    /// The table whose source starts at `start`: its range and its rows.
    func table(at start: Int) -> (range: NSRange, table: NoteTable)? {
        guard let view else { return nil }
        let string = view.string as NSString
        guard start >= 0, start < string.length else { return nil }
        guard let block = blocks(NoteMarkdown.lines(view.string), string)[start], case .table = block.block,
              block.whole.location == start else { return nil }
        return (block.whole, NoteTable(string.substring(with: block.whole)))
    }

    /// Writes in a cell (leaving the cell being written in).
    func editCell(table start: Int, row: Int, column: Int, caretAtStart: Bool = false) {
        guard let view else { return }
        if let edit = cellEdit, edit.table != start { finishCell(caret: nil) }
        guard let (range, table) = table(at: start) else { return }
        let row = min(max(0, row), table.rowCount - 1)
        let column = min(max(0, column), table.columnCount - 1)
        if cellOriginal == nil { cellOriginal = (range, (view.string as NSString).substring(with: range)) }
        let first = cellEdit == nil
        cellEdit = CellEdit(table: start, row: row, column: column)
        if first {
            // The page's caret leaves the table, so it stays drawn as a table once the writing is done.
            let selection = view.selectedRange()
            if NSIntersectionRange(selection, range).length > 0 || NSLocationInRange(selection.location, range) {
                view.setSelectedRange(NSRange(location: range.location, length: 0))
            }
        }
        restyle(around: range)
        view.showCellField(table.cell(row, column), header: row == 0, caretAtStart: caretAtStart)
    }

    /// The words in the box changed: into the Markdown, and the table drawn again around them.
    func cellChanged(_ words: String) {
        guard let view, let edit = cellEdit, let (range, table) = table(at: edit.table) else { return }
        var changed = table
        changed.setCell(edit.row, edit.column, words)
        replaceTable(range, with: changed.source)
    }

    /// The table's source replaced without an undo of its own (the writing in a table is undone at once, when it's
    /// finished), and drawn again with the box over its cell.
    private func replaceTable(_ range: NSRange, with source: String) {
        guard let view, source != (view.string as NSString).substring(with: range) else { return }
        view.undoManager?.disableUndoRegistration()
        if view.shouldChangeText(in: range, replacementString: source) {
            view.textStorage?.replaceCharacters(in: range, with: source)
            view.didChangeText()
        }
        view.undoManager?.enableUndoRegistration()
        restyle(around: NSRange(location: range.location, length: (source as NSString).length))
        view.placeCellField()
    }

    /// Goes to another cell: `rows` down and `columns` along (Tab from the last cell adds a row; past the first
    /// or last row the writing in the table ends, the caret above or below it).
    func moveCell(rows: Int, columns: Int, wrap: Bool, addRow: Bool = false) {
        guard let view, let edit = cellEdit, var (range, table) = table(at: edit.table) else { return }
        var row = edit.row + rows, column = edit.column + columns
        if wrap {
            if column >= table.columnCount { column = 0; row += 1 }
            if column < 0 { column = table.columnCount - 1; row -= 1 }
        }
        if row >= table.rowCount {
            guard addRow else { finishCell(caret: below(range)); return }
            table.insertRow(at: table.rowCount)
            replaceTable(range, with: table.source)
            range.length = (table.source as NSString).length
        }
        if row < 0 {
            if rows < 0, range.location > 0 { finishCell(caret: range.location - 1) }
            return
        }
        guard view.cellField != nil else { return }
        editCell(table: edit.table, row: row, column: column, caretAtStart: columns > 0 && !wrap)
    }

    /// Where the line after the table starts (a new empty line when the table ends the note).
    func below(_ range: NSRange) -> Int {
        guard let view else { return 0 }
        let string = view.string as NSString
        let end = NSMaxRange(range)
        if end < string.length { return end + 1 }
        if view.shouldChangeText(in: NSRange(location: end, length: 0), replacementString: "\n") {
            view.textStorage?.replaceCharacters(in: NSRange(location: end, length: 0), with: "\n")
            view.didChangeText()
        }
        return end + 1
    }

    /// The writing in the cells ends: all of it one undo, the table drawn as a table, the caret at `caret` (nil:
    /// where the page's caret was).
    func finishCell(caret: Int?) {
        guard let view, let edit = cellEdit else { return }
        cellEdit = nil
        view.closeCellField()
        var tableRange: NSRange?
        if let original = cellOriginal, let now = table(at: edit.table)?.range {
            tableRange = now
            let current = (view.string as NSString).substring(with: now)
            if current != original.source {
                // Back to how it was (quietly), then the whole change at once (one undo).
                view.undoManager?.disableUndoRegistration()
                view.textStorage?.replaceCharacters(in: now, with: original.source)
                view.undoManager?.enableUndoRegistration()
                let back = NSRange(location: now.location, length: (original.source as NSString).length)
                if view.shouldChangeText(in: back, replacementString: current) {
                    view.textStorage?.replaceCharacters(in: back, with: current)
                    view.didChangeText()
                    view.undoManager?.setActionName(String(localized: "编辑表格"))
                }
            }
        }
        cellOriginal = nil
        caretLine = nil
        if let target = caret, target <= (view.string as NSString).length {
            view.engaged = true
            view.window?.makeFirstResponder(view)
            view.setSelectedRange(NSRange(location: target, length: 0))
            caretLine = nil
        } else if view.window?.firstResponder == nil || view.window?.firstResponder === view.window {
            view.window?.makeFirstResponder(view)
        }
        if let tableRange { restyle(around: tableRange) } else { restyle() }
    }

    /// A row or a column added or removed (the table's menu): one undo.
    func changeTable(_ start: Int, _ change: (inout NoteTable) -> Void) {
        if cellEdit != nil { finishCell(caret: nil) }
        guard let view, let (range, table) = table(at: start) else { return }
        var changed = table
        change(&changed)
        guard changed.source != table.source, view.shouldChangeText(in: range, replacementString: changed.source) else { return }
        view.textStorage?.replaceCharacters(in: range, with: changed.source)
        view.didChangeText()
        view.undoManager?.setActionName(String(localized: "编辑表格"))
        // The change isn't the caret's line: the table stays drawn.
        caretLine = nil
        restyle(around: NSRange(location: range.location, length: (changed.source as NSString).length))
    }

    var cellInk: NSColor { ink }
    var cellAccent: NSColor { accent }
}

/// The box a table cell is written in, over the cell.
final class TableCellField: NSTextView {
    var changed: ((String) -> Void)?
    var command: ((Selector) -> Bool)?
    var left: (() -> Void)?
    var accent: NSColor = .controlAccentColor {
        didSet { layer?.borderColor = accent.cgColor }
    }
    /// Its own undo (the page's undo takes the table's change once the writing is done).
    private let ownUndo = UndoManager()
    override var undoManager: UndoManager? { ownUndo }

    override func didChangeText() {
        super.didChangeText()
        changed?(string)
    }

    override func doCommand(by selector: Selector) {
        if command?(selector) == true { return }
        super.doCommand(by: selector)
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { DispatchQueue.main.async { [weak self] in self?.left?() } }
        return resigned
    }


    /// The caret is on the box's first / last line (↑ / ↓ leave the cell from there).
    func caretOnEdgeLine(last: Bool) -> Bool {
        guard let layout = layoutManager, let container = textContainer else { return true }
        let text = string as NSString
        guard text.length > 0 else { return true }
        layout.ensureLayout(for: container)
        let at = selectedRange().location
        let lineOf: (Int) -> CGFloat = { index in
            if index >= text.length, text.character(at: text.length - 1) == 10 { return layout.extraLineFragmentRect.minY }
            return layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: min(index, text.length - 1)), effectiveRange: nil).minY
        }
        return abs(lineOf(at) - lineOf(last ? text.length : 0)) < 0.5
    }
}

extension NoteTextView {
    /// Where a table's picture is drawn (its source starts at `start`), and the picture.
    func tableFrame(_ start: Int) -> (NSRect, NoteImage)? {
        guard let storage = textStorage, start >= 0, start < storage.length,
              let picture = storage.attribute(.noteImage, at: start, effectiveRange: nil) as? NoteImage, picture.kind == "table",
              let layout = layoutManager else { return nil }
        let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: start, length: 1), actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }
        layout.ensureLayout(forGlyphRange: glyphs)
        let origin = textContainerOrigin
        let used = layout.lineFragmentUsedRect(forGlyphAt: glyphs.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
        return (NSRect(x: origin.x + picture.indent, y: used.maxY + 6, width: picture.size.width, height: picture.size.height), picture)
    }

    /// The box over the cell being written in, holding `words`.
    func showCellField(_ words: String, header: Bool, caretAtStart: Bool) {
        guard let coordinator, let edit = coordinator.cellEdit else { return }
        let field = cellField ?? makeCellField()
        let alignment = tableFrame(edit.table)?.1.grid?.alignment(edit.column) ?? .left
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.alignment = alignment
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14, weight: header ? .semibold : .regular),
                                                         .foregroundColor: coordinator.cellInk, .paragraphStyle: style]
        field.accent = coordinator.cellAccent
        field.insertionPointColor = coordinator.cellInk
        field.typingAttributes = attributes
        field.textStorage?.setAttributedString(NSAttributedString(string: words, attributes: attributes))
        field.undoManager?.removeAllActions()
        let length = (words as NSString).length
        field.setSelectedRange(NSRange(location: caretAtStart ? 0 : length, length: 0))
        if field.superview == nil { addSubview(field) }
        placeCellField()
        window?.makeFirstResponder(field)
        field.needsDisplay = true
    }

    /// The box put over its cell (after the table is drawn again: a cell grows as its words wrap).
    func placeCellField() {
        guard let field = cellField, let edit = coordinator?.cellEdit, let (frame, picture) = tableFrame(edit.table),
              let grid = picture.grid else { return }
        var rect = grid.cell(edit.row, edit.column).offsetBy(dx: frame.minX, dy: frame.minY)
        // The cell's width first: its words are measured at that width.
        if field.frame.width != rect.width { field.setFrameSize(NSSize(width: rect.width, height: field.frame.height)) }
        if let layout = field.layoutManager, let container = field.textContainer {
            layout.ensureLayout(for: container)
            rect.size.height = max(rect.height, ceil(layout.usedRect(for: container).height) + field.textContainerInset.height * 2)
        }
        if field.frame != rect { field.frame = rect }
        field.needsDisplay = true
    }

    func closeCellField() {
        guard let field = cellField else { return }
        cellField = nil
        field.changed = nil
        field.left = nil
        if window?.firstResponder === field { window?.makeFirstResponder(self) }
        field.removeFromSuperview()
    }

    private func makeCellField() -> TableCellField {
        // Wide enough to lay its words out before it's placed over its cell.
        let field = TableCellField(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
        // The cell's outline, in the accent colour.
        field.wantsLayer = true
        field.layer?.borderWidth = 2
        field.layer?.cornerRadius = 2
        field.isRichText = false
        field.importsGraphics = false
        field.allowsUndo = true
        field.drawsBackground = false
        field.isVerticallyResizable = false
        field.isHorizontallyResizable = false
        field.textContainerInset = NSSize(width: 10, height: 7)
        field.textContainer?.lineFragmentPadding = 0
        field.textContainer?.widthTracksTextView = true
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.isAutomaticTextReplacementEnabled = false
        field.isAutomaticSpellingCorrectionEnabled = false
        field.isAutomaticLinkDetectionEnabled = false
        field.smartInsertDeleteEnabled = false
        field.usesFindBar = false
        field.changed = { [weak self] words in
            self?.coordinator?.cellChanged(words)
        }
        field.command = { [weak self, weak field] selector in
            guard let self, let field, let coordinator = self.coordinator else { return false }
            let text = field.string as NSString
            let selection = field.selectedRange()
            let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                coordinator.moveCell(rows: 0, columns: 1, wrap: true, addRow: true)
            case #selector(NSResponder.insertBacktab(_:)):
                coordinator.moveCell(rows: 0, columns: -1, wrap: true)
            case #selector(NSResponder.insertNewline(_:)) where shift,
                 #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)),
                 #selector(NSResponder.insertLineBreak(_:)):
                field.insertText("\n", replacementRange: selection)
            case #selector(NSResponder.insertNewline(_:)):
                coordinator.moveCell(rows: 1, columns: 0, wrap: false)
            case #selector(NSResponder.cancelOperation(_:)):
                if let edit = coordinator.cellEdit, let range = coordinator.table(at: edit.table)?.range {
                    coordinator.finishCell(caret: coordinator.below(range))
                } else {
                    coordinator.finishCell(caret: nil)
                }
            case #selector(NSResponder.moveUp(_:)) where field.caretOnEdgeLine(last: false):
                coordinator.moveCell(rows: -1, columns: 0, wrap: false)
            case #selector(NSResponder.moveDown(_:)) where field.caretOnEdgeLine(last: true):
                coordinator.moveCell(rows: 1, columns: 0, wrap: false)
            case #selector(NSResponder.moveLeft(_:)) where selection.length == 0 && selection.location == 0:
                guard let edit = coordinator.cellEdit, edit.column > 0 || edit.row > 0 else { return true }
                coordinator.moveCell(rows: 0, columns: -1, wrap: true)
            case #selector(NSResponder.moveRight(_:)) where selection.length == 0 && selection.location == text.length:
                guard let edit = coordinator.cellEdit, let table = coordinator.table(at: edit.table)?.table,
                      edit.column < table.columnCount - 1 || edit.row < table.rowCount - 1 else { return true }
                coordinator.moveCell(rows: 0, columns: 1, wrap: true)
            default:
                return false
            }
            return true
        }
        field.left = { [weak self, weak field] in
            // Left for somewhere else (another app, the sidebar, the page): the writing in the table is done.
            guard let self, let field, self.cellField === field, self.window?.firstResponder !== field else { return }
            self.coordinator?.finishCell(caret: nil)
        }
        cellField = field
        return field
    }
}
#endif
