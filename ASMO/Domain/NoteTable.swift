import Foundation

/// A Markdown table, edited cell by cell while it stays drawn as a table: what a cell holds (to write in it), and
/// the table's source after a cell, a row or a column changes. Lines keep how they were written (spacing,
/// alignment marks, a callout's "> "); only what changes is rewritten.
public struct NoteTable: Equatable, Sendable {
    /// The table's lines as written.
    public private(set) var lines: [String]
    /// Which line each row is (the header first; the "|---|" line and empty lines are not rows).
    public private(set) var rowLines: [Int] = []
    /// The "|---|" line.
    public private(set) var separatorLine: Int?

    public init(_ source: String) {
        lines = source.components(separatedBy: "\n")
        parse()
    }

    /// The table as Markdown.
    public var source: String { lines.joined(separator: "\n") }

    /// Where the caret goes beside a table whose source is `range` in a note `length` long, so the table stays
    /// drawn: the start of the line below it, or else the end of the line above it (nil: the table is the
    /// whole note).
    public static func caret(beside range: NSRange, length: Int) -> Int? {
        let end = range.location + range.length
        if end < length { return end + 1 }
        if range.location > 0 { return range.location - 1 }
        return nil
    }

    public var rowCount: Int { rowLines.count }

    /// The most cells any row (or the "|---|" line) has.
    public var columnCount: Int {
        let counts = rowLines.map { cells(of: $0).count } + (separatorLine.map { [cells(of: $0).count] } ?? [])
        return max(1, counts.max() ?? 1)
    }

    /// Each row's cells as written (marks kept, "\|" still escaped).
    public var rows: [[String]] {
        rowLines.map { line in
            let (_, text) = NoteMarkdown.unquoted(lines[line])
            let ns = text as NSString
            return NoteMarkdown.tableCells(text).cells.map { ns.substring(with: $0) }
        }
    }

    /// A cell's words to write in: "\|" as "|", "<br>" as a new line ("" past the row's end).
    public func cell(_ row: Int, _ column: Int) -> String {
        guard row >= 0, row < rowLines.count else { return "" }
        let cells = rows[row]
        guard column >= 0, column < cells.count else { return "" }
        return Self.unescaped(cells[column])
    }

    /// A cell's words written back: "|" becomes "\|", a new line "<br>". A row too short gets the cells it lacks.
    public mutating func setCell(_ row: Int, _ column: Int, _ words: String) {
        guard row >= 0, row < rowLines.count, column >= 0 else { return }
        let index = rowLines[row]
        let (prefix, text) = split(lines[index])
        var cells = NoteMarkdown.tableCells(text).cells.map { (text as NSString).substring(with: $0) }
        let escaped = Self.escaped(words)
        if column < cells.count {
            // Only the cell's words change; the rest of the line stays as written.
            let parsed = NoteMarkdown.tableCells(text)
            let range = parsed.cells[column]
            let ns = text as NSString
            let replaced: String
            if range.length == 0 {
                // An empty cell: its words, a space either side, between its bars.
                let open = parsed.bars[column], close = column + 1 < parsed.bars.count ? parsed.bars[column + 1] : ns.length
                let inner = escaped.isEmpty ? " " : " " + escaped + " "
                replaced = ns.replacingCharacters(in: NSRange(location: open + 1, length: close - open - 1), with: inner)
            } else {
                replaced = ns.replacingCharacters(in: range, with: escaped)
            }
            lines[index] = prefix + replaced
        } else {
            while cells.count < column { cells.append("") }
            cells.append(escaped)
            lines[index] = prefix + Self.row(cells)
        }
    }

    /// A new empty row before row `at` (at most `rowCount`: after the last; never above the header).
    public mutating func insertRow(at row: Int) {
        let at = min(max(1, row), rowLines.count)
        let prefix = quotePrefix
        let blank = prefix + Self.row(Array(repeating: "", count: columnCount))
        // After the row above it (the header's row goes after the "|---|" line).
        let line: Int
        if at == 1 { line = (separatorLine ?? rowLines[0]) + 1 } else { line = rowLines[at - 1] + 1 }
        lines.insert(blank, at: line)
        parse()
    }

    /// Removes a row (not the header: a table needs one).
    public mutating func deleteRow(_ row: Int) {
        guard row >= 1, row < rowLines.count else { return }
        lines.remove(at: rowLines[row])
        parse()
    }

    /// A new empty column before column `at` (at most `columnCount`: after the last).
    public mutating func insertColumn(at column: Int) {
        let at = min(max(0, column), columnCount)
        let width = columnCount
        for index in rowLines + (separatorLine.map { [$0] } ?? []) {
            var cells = cells(of: index)
            while cells.count < width { cells.append(index == separatorLine ? "---" : "") }
            cells.insert(index == separatorLine ? "---" : "", at: at)
            lines[index] = split(lines[index]).prefix + Self.row(cells)
        }
    }

    /// Removes a column (a table keeps at least one).
    public mutating func deleteColumn(_ column: Int) {
        guard columnCount > 1, column >= 0, column < columnCount else { return }
        for index in rowLines + (separatorLine.map { [$0] } ?? []) {
            var cells = cells(of: index)
            guard column < cells.count else { continue }
            cells.remove(at: column)
            lines[index] = split(lines[index]).prefix + Self.row(cells)
        }
    }

    // MARK: Lines

    private mutating func parse() {
        rowLines = []
        separatorLine = nil
        for (index, line) in lines.enumerated() {
            let text = NoteMarkdown.unquoted(line).text
            if index == 1, NoteMarkdown.isTableSeparator(text) { separatorLine = index; continue }
            if !text.trimmingCharacters(in: .whitespaces).isEmpty { rowLines.append(index) }
        }
    }

    /// The line's cells as written.
    private func cells(of index: Int) -> [String] {
        let text = split(lines[index]).text
        return NoteMarkdown.tableCells(text).cells.map { (text as NSString).substring(with: $0) }
    }

    /// A line's "> " (in a callout) and the row after it.
    private func split(_ line: String) -> (prefix: String, text: String) {
        let (length, text) = NoteMarkdown.unquoted(line)
        return (String((line as NSString).substring(to: length)), text)
    }

    /// The "> " the table's lines start with (a table in a callout), from its header.
    private var quotePrefix: String { rowLines.first.map { split(lines[$0]).prefix } ?? "" }

    private static func row(_ cells: [String]) -> String {
        "| " + cells.map { $0.isEmpty ? "" : $0 }.joined(separator: " | ") + " |"
    }

    static func escaped(_ words: String) -> String {
        words.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\n", with: "<br>")
            .trimmingCharacters(in: .whitespaces)
    }

    static func unescaped(_ written: String) -> String {
        written.replacingOccurrences(of: "\\|", with: "|")
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
    }
}
