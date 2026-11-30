import Foundation

/// Rich text from other note apps (Apple Notes' HTML, Evernote's ENML) turned into the Markdown 逐日 keeps. It reads
/// tag by tag and forgives what isn't well formed: headings, paragraphs and line breaks, bold, italic, strikethrough,
/// links, nested lists, checklists, quotes, code, rules, tables and pictures. Anything else keeps its text.
public enum HTMLMarkdown {
    /// `picture`: what to write for a picture (`src`, or an Evernote `<en-media>`'s hash and type); nil drops it.
    public static func convert(_ html: String, picture: @escaping (Picture) -> String? = { $0.source.map { "![](\($0))" } }) -> String {
        var writer = Writer(picture: picture)
        writer.run(html)
        return writer.finish()
    }

    public struct Picture: Equatable, Sendable {
        /// An `<img>`'s src (a URL or a data: URI).
        public var source: String?
        /// An Evernote `<en-media>`: the MD5 of its resource, and its type.
        public var hash: String?
        public var type: String?
    }

    /// `&amp;` `&lt;` `&nbsp;` `&#20013;` `&#x4E2D;` …
    public static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[amp...]
            if let semi = after.prefix(12).firstIndex(of: ";") {
                let name = String(after[after.index(after: amp)..<semi])
                if let value = entity(name) {
                    out += value
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            out += "&"
            rest = after.dropFirst()
        }
        return out + rest
    }

    private static func entity(_ name: String) -> String? {
        switch name {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos", "#39": return "'"
        case "nbsp", "#160": return " "
        default:
            if name.hasPrefix("#x") || name.hasPrefix("#X"), let code = UInt32(name.dropFirst(2), radix: 16), let scalar = Unicode.Scalar(code) {
                return String(Character(scalar))
            }
            if name.hasPrefix("#"), let code = UInt32(name.dropFirst()), let scalar = Unicode.Scalar(code) {
                return String(Character(scalar))
            }
            return nil
        }
    }

    // MARK: The writer

    private struct Writer {
        let picture: (Picture) -> String?
        var out = ""
        /// Open lists, innermost last: ordered, and the next number.
        var lists: [(ordered: Bool, next: Int)] = []
        var quote = 0
        var pre = 0
        var links: [String?] = []
        /// At the start of a line: the quote marks and the list's indent come before the next text.
        var lineStart = true
        var indent = ""
        /// Inside a table: its rows, the row being read, the cell being read.
        var table: [[String]]?
        var row: [String] = []
        var cell: String?
        var skip = 0

        init(picture: @escaping (Picture) -> String?) { self.picture = picture }

        mutating func run(_ html: String) {
            var i = html.startIndex
            while i < html.endIndex {
                if html[i] == "<", let close = html[i...].firstIndex(of: ">") {
                    let inner = html[html.index(after: i)..<close]
                    if inner.hasPrefix("!--") {
                        // A comment: up to its own end.
                        if let end = html.range(of: "-->", range: i..<html.endIndex) { i = end.upperBound; continue }
                    }
                    tag(String(inner))
                    i = html.index(after: close)
                } else {
                    let next = html[i...].firstIndex(of: "<") ?? html.endIndex
                    if skip == 0 { text(HTMLMarkdown.decodeEntities(String(html[i..<next]))) }
                    i = next
                }
            }
        }

        mutating func finish() -> String {
            var lines = out.components(separatedBy: "\n").map { line -> String in
                var line = line
                while line.hasSuffix(" ") && !line.hasSuffix("  ") { line.removeLast() }
                return line.trimmingCharacters(in: CharacterSet(charactersIn: " ")) == "" ? "" : line
            }
            // At most one blank line in a row; none at the ends.
            var kept: [String] = []
            for line in lines where !(line.isEmpty && (kept.last?.isEmpty ?? true)) { kept.append(line) }
            while kept.last?.isEmpty == true { kept.removeLast() }
            lines = kept
            return lines.joined(separator: "\n")
        }

        // MARK: Text

        mutating func write(_ piece: String) {
            if cell != nil { cell! += piece; return }
            if lineStart && !piece.isEmpty {
                out += String(repeating: "> ", count: quote) + indent
                lineStart = false
            }
            out += piece
        }

        mutating func text(_ raw: String) {
            if pre > 0 {
                for (n, part) in raw.components(separatedBy: "\n").enumerated() {
                    if n > 0 { newline() }
                    write(part)
                }
                return
            }
            var collapsed = raw.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
            while collapsed.contains("  ") { collapsed = collapsed.replacingOccurrences(of: "  ", with: " ") }
            if lineStart || (cell?.isEmpty ?? false) || (cell?.hasSuffix(" ") ?? false) || (cell == nil && (out.hasSuffix(" ") || out.hasSuffix("\n"))) {
                while collapsed.hasPrefix(" ") { collapsed.removeFirst() }
            }
            if !collapsed.isEmpty { write(collapsed) }
        }

        mutating func newline() {
            if cell != nil { cell! += "<br>"; return }
            if lineStart && out.hasSuffix("\n") && quote == 0 && indent.isEmpty {
                // An empty line is kept (the gap between paragraphs), but never more than one.
                if !out.hasSuffix("\n\n") && !out.isEmpty { out += "\n" }
                return
            }
            out += "\n"
            lineStart = true
        }

        /// The current line ends, if anything is on it.
        mutating func endLine() {
            if cell != nil { return }
            if !lineStart { out += "\n"; lineStart = true }
        }

        /// A blank line before the next block.
        mutating func block() {
            if cell != nil { return }
            endLine()
            if !out.isEmpty && !out.hasSuffix("\n\n") && lists.isEmpty && quote == 0 { out += "\n" }
        }

        // MARK: Tags

        mutating func tag(_ raw: String) {
            var body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let closing = body.hasPrefix("/")
            if closing { body.removeFirst() }
            let selfClosing = body.hasSuffix("/")
            if selfClosing { body.removeLast() }
            let name = String(body.prefix { !$0.isWhitespace }).lowercased()
            let attributes = Self.attributes(String(body.dropFirst(name.count)))

            switch name {
            case "script", "style", "head", "title":
                skip += closing ? -1 : (selfClosing ? 0 : 1)
                skip = max(skip, 0)
            case "br":
                newline()
            case "p":
                block()
            case "div":
                // Apple Notes writes one <div> per line; an empty one (<div><br></div>) is a blank line.
                if closing { endLine() } else if !lineStart { endLine() }
            case "h1", "h2", "h3", "h4", "h5", "h6":
                if closing { endLine(); block() } else {
                    block()
                    write(String(repeating: "#", count: Int(String(name.dropFirst())) ?? 1) + " ")
                }
            case "b", "strong":
                write("**")
            case "i", "em":
                write("*")
            case "s", "strike", "del":
                write("~~")
            case "code", "tt":
                if pre == 0 { write("`") }
            case "pre":
                if closing {
                    pre = max(pre - 1, 0)
                    endLine(); write("```"); endLine(); block()
                } else {
                    block(); write("```"); endLine(); pre += 1
                }
            case "blockquote":
                if closing { endLine(); quote = max(quote - 1, 0); block() } else { block(); quote += 1 }
            case "hr":
                block(); write("---"); endLine(); block()
            case "a":
                if closing {
                    if let href = links.popLast() ?? nil { write("](\(href))") }
                } else {
                    let href = attributes["href"].flatMap { $0.isEmpty || $0.hasPrefix("#") ? nil : $0 }
                    links.append(href)
                    if href != nil { write("[") }
                }
            case "ul", "ol":
                if closing {
                    _ = lists.popLast()
                    indent = String(repeating: "  ", count: max(lists.count - 1, 0))
                    endLine()
                    if lists.isEmpty { block() }
                } else {
                    if lists.isEmpty { block() } else { endLine() }
                    lists.append((name == "ol", Int(attributes["start"] ?? "") ?? 1))
                }
            case "li":
                if closing { endLine(); return }
                endLine()
                indent = String(repeating: "  ", count: max(lists.count - 1, 0))
                if lists.isEmpty { write("- ") } else if lists[lists.count - 1].ordered {
                    write("\(lists[lists.count - 1].next). ")
                    lists[lists.count - 1].next += 1
                } else {
                    write("- ")
                }
                if attributes["class"]?.contains("checked") == true { write("[x] ") }
                else if attributes["class"]?.contains("unchecked") == true || attributes["data-checked"] == "false" { write("[ ] ") }
                // The list item's own text is indented under its marker on later lines.
                indent += "  "
                lineStart = false
            case "en-todo":
                write(attributes["checked"] == "true" ? "[x] " : "[ ] ")
            case "img":
                if let made = picture(Picture(source: attributes["src"], hash: nil, type: nil)) { write(made) }
            case "en-media":
                if let made = picture(Picture(source: nil, hash: attributes["hash"], type: attributes["type"])) { write(made) }
            case "table":
                if closing { flushTable() } else { block(); table = [] }
            case "tr":
                if closing { if table != nil, !row.isEmpty { table!.append(row) }; row = [] } else { row = [] }
            case "td", "th":
                if closing {
                    if let made = cell { row.append(made.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "|", with: "\\|")) }
                    cell = nil
                } else if table != nil {
                    cell = ""
                }
            default:
                break
            }
        }

        mutating func flushTable() {
            guard let rows = table else { return }
            table = nil
            cell = nil
            guard let width = rows.map(\.count).max(), width > 0 else { return }
            let padded = rows.map { $0 + Array(repeating: "", count: width - $0.count) }
            block()
            write("| " + padded[0].joined(separator: " | ") + " |"); endLine()
            write("|" + Array(repeating: " --- |", count: width).joined()); endLine()
            for line in padded.dropFirst() { write("| " + line.joined(separator: " | ") + " |"); endLine() }
            block()
        }

        /// `href="x" class='y' checked` → ["href": "x", "class": "y", "checked": ""].
        static func attributes(_ text: String) -> [String: String] {
            var out: [String: String] = [:]
            var i = text.startIndex
            while i < text.endIndex {
                while i < text.endIndex, text[i].isWhitespace { i = text.index(after: i) }
                let nameStart = i
                while i < text.endIndex, !text[i].isWhitespace, text[i] != "=" { i = text.index(after: i) }
                let name = text[nameStart..<i].lowercased()
                guard !name.isEmpty else { if i < text.endIndex { i = text.index(after: i) }; continue }
                while i < text.endIndex, text[i].isWhitespace { i = text.index(after: i) }
                guard i < text.endIndex, text[i] == "=" else { out[name] = ""; continue }
                i = text.index(after: i)
                while i < text.endIndex, text[i].isWhitespace { i = text.index(after: i) }
                guard i < text.endIndex else { out[name] = ""; break }
                if text[i] == "\"" || text[i] == "'" {
                    let quoteMark = text[i]
                    let start = text.index(after: i)
                    let end = text[start...].firstIndex(of: quoteMark) ?? text.endIndex
                    out[name] = HTMLMarkdown.decodeEntities(String(text[start..<end]))
                    i = end < text.endIndex ? text.index(after: end) : end
                } else {
                    let start = i
                    while i < text.endIndex, !text[i].isWhitespace { i = text.index(after: i) }
                    out[name] = HTMLMarkdown.decodeEntities(String(text[start..<i]))
                }
            }
            return out
        }
    }
}
