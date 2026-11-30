import Foundation

/// A Notion export ("Markdown & CSV", unzipped) made into a plain notes folder: the 32-character ids Notion puts on
/// every file and folder name go, links between pages follow the new names, and each database (a CSV) becomes a
/// note with a table. Pictures and files stay beside the pages that show them.
public enum NotionImport {
    /// "Reading list 1a2b…(32 hex).md" → "Reading list.md"; "Trip 1a2b….csv" → "Trip.csv"; other names stay.
    public static func cleanName(_ name: String) -> String {
        let ext = (name as NSString).pathExtension
        var stem = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        var suffix = ""
        if stem.hasSuffix("_all") { suffix = "_all"; stem.removeLast(4) }
        if let range = stem.range(of: #"\s[0-9a-f]{32}$"#, options: .regularExpression) { stem.removeSubrange(range) }
        stem = stem.trimmingCharacters(in: .whitespaces)
        if stem.isEmpty { stem = "无标题" }
        return stem + suffix + (ext.isEmpty ? "" : "." + ext)
    }

    /// A path inside the export, every part cleaned.
    public static func cleanPath(_ path: String) -> String {
        path.split(separator: "/", omittingEmptySubsequences: false).map { cleanName(String($0)) }.joined(separator: "/")
    }

    /// What each file of the export becomes: source path → path in the notes (both relative to the export's top).
    /// Databases come back as notes with a table; when Notion wrote both "X.csv" and "X_all.csv", the fuller one is
    /// used. Two files that would end up with one name keep apart ("Title 2.md").
    public static func plan(_ files: [String]) -> [String: String] {
        let csvs = Set(files.filter { $0.lowercased().hasSuffix(".csv") })
        var taken = Set<String>()
        var out: [String: String] = [:]
        for file in files.sorted() {
            if file.hasSuffix("/.DS_Store") || file == ".DS_Store" { continue }
            let lower = file.lowercased()
            var target = cleanPath(file)
            if lower.hasSuffix(".csv") {
                if !lower.hasSuffix("_all.csv"), csvs.contains(String(file.dropLast(4)) + "_all.csv") { continue }
                target = String(target.dropLast(4))
                if target.hasSuffix("_all") { target.removeLast(4) }
                target += ".md"
            }
            var unique = target
            var n = 2
            while taken.contains(unique.lowercased()) {
                let ext = (target as NSString).pathExtension
                let stem = ext.isEmpty ? target : String(target.dropLast(ext.count + 1))
                unique = "\(stem) \(n)" + (ext.isEmpty ? "" : "." + ext)
                n += 1
            }
            taken.insert(unique.lowercased())
            out[file] = unique
        }
        return out
    }

    /// A page's links and pictures pointed at the cleaned names (Notion writes them percent-encoded and relative).
    /// Web links are left as they are.
    public static func rewrite(_ markdown: String) -> String {
        let pattern = #"\]\(([^)\s]+)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return markdown }
        let text = markdown as NSString
        var out = ""
        var last = 0
        for match in regex.matches(in: markdown, range: NSRange(location: 0, length: text.length)) {
            let target = text.substring(with: match.range(at: 1))
            out += text.substring(with: NSRange(location: last, length: match.range.location - last))
            if target.contains("://") || target.hasPrefix("mailto:") || target.hasPrefix("#") {
                out += text.substring(with: match.range)
            } else {
                let decoded = target.removingPercentEncoding ?? target
                var cleaned = cleanPath(decoded)
                if cleaned.lowercased().hasSuffix(".csv") {
                    cleaned = String(cleaned.dropLast(4))
                    if cleaned.hasSuffix("_all") { cleaned.removeLast(4) }
                    cleaned += ".md"
                }
                out += "](<\(cleaned)>)"
            }
            last = match.range.location + match.range.length
        }
        out += text.substring(from: last)
        return out
    }

    /// A database's CSV as a Markdown table, under its title.
    public static func table(csv: String, title: String) -> String {
        let rows = parseCSV(csv.hasPrefix("\u{FEFF}") ? String(csv.dropFirst()) : csv).filter { !$0.allSatisfy(\.isEmpty) }
        guard let header = rows.first else { return "# \(title)\n" }
        let width = rows.map(\.count).max() ?? header.count
        func line(_ cells: [String]) -> String {
            let padded = cells + Array(repeating: "", count: max(0, width - cells.count))
            return "| " + padded.map { $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: "<br>") }
                .joined(separator: " | ") + " |"
        }
        var lines = ["# \(title)", "", line(header), "|" + Array(repeating: " --- |", count: width).joined()]
        lines += rows.dropFirst().map(line)
        return lines.joined(separator: "\n") + "\n"
    }

    /// RFC 4180: commas, quotes doubled inside quoted fields, line breaks inside quotes.
    public static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = Array(text)
        chars.append("\n")
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": quoted = true
                case ",": row.append(field); field = ""
                case "\r\n", "\n", "\r":
                    row.append(field); field = ""
                    rows.append(row); row = []
                default: field.append(c)
                }
            }
            i += 1
        }
        if rows.last == [""] { rows.removeLast() }
        return rows
    }
}
