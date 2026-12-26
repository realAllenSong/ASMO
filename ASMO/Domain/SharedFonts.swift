#if os(macOS)
import AppKit

/// One font object per face and size for the characters the page's font can't draw (Chinese, symbols).
/// Left to itself the text system makes a new substitute font for every such run of text, each with its own
/// 350 KB width table: a page of Chinese then holds hundreds of copies of the same font (100+ MB).
enum SharedFonts {
    nonisolated(unsafe) private static var known: [String: NSFont] = [:]
    nonisolated(unsafe) private static var shared = Set<ObjectIdentifier>()
    /// For a substitute (Chinese is drawn with PingFang): the page's own font at its size and weight. Bold, italic
    /// and sizes are worked out from that one (PingFang can't be made bold by name); the text system then picks
    /// the matching substitute again. Any other font is itself.
    static func base(of font: NSFont) -> NSFont {
        guard shared.contains(ObjectIdentifier(font)) else { return font }
        let name = font.fontName.lowercased()
        let weight: NSFont.Weight = name.contains("heavy") || name.contains("black") ? .heavy
            : name.contains("semibold") ? .semibold : name.contains("bold") ? .bold
            : name.contains("medium") ? .medium : name.contains("light") || name.contains("thin") ? .light : .regular
        return NSFont.systemFont(ofSize: font.pointSize, weight: weight)
    }

    private static func unique(_ font: NSFont) -> NSFont {
        let key = font.fontName + "|" + String(Double(font.pointSize))
        if let existing = known[key] { return existing }
        known[key] = font
        shared.insert(ObjectIdentifier(font))
        return font
    }

    /// Which UTF-16 units belong to characters that draw nothing themselves (joiners, direction marks, variation
    /// selectors, a byte order mark).
    static func invisible(_ text: String, count: Int) -> [Bool] {
        var found = [Bool](repeating: false, count: count)
        var at = 0
        for scalar in text.unicodeScalars {
            let units = scalar.value > 0xFFFF ? 2 : 1
            if scalar.properties.isDefaultIgnorableCodePoint { for unit in at..<min(count, at + units) { found[unit] = true } }
            at += units
        }
        return found
    }

    /// Gives every run of characters its font from the shared set, so the text system has nothing to substitute.
    static func apply(to text: NSMutableAttributedString, in range: NSRange) {
        guard range.length > 0, NSMaxRange(range) <= text.length else { return }
        let string = text.string as NSString
        var changes: [(NSRange, NSFont)] = []
        text.enumerateAttribute(.font, in: range) { value, run, _ in
            guard let font = value as? NSFont else { return }
            if shared.contains(ObjectIdentifier(font)) { return }
            var characters = [unichar](repeating: 0, count: run.length)
            string.getCharacters(&characters, range: run)
            var glyphs = [CGGlyph](repeating: 0, count: run.length)
            if CTFontGetGlyphsForCharacters(font, characters, &glyphs, run.length) { return }
            // Runs of characters this font has no glyph for. Marks that are never seen (line breaks, tabs, the marks
            // Contacts puts around a name in "Allen's 25th Birthday") start none: looked up on their own they got a
            // font that draws them, as a "?" in a box, or as whatever else is installed on that Mac. Inside a run
            // they stay in it (a family emoji is one picture held together by them).
            let string16 = string.substring(with: run)
            let unseen = invisible(string16, count: run.length)
            var start: Int?
            func close(_ end: Int) {
                guard let from = start else { return }
                start = nil
                let piece = NSRange(location: run.location + from, length: end - from)
                let substitute = CTFontCreateForString(font, string.substring(with: piece) as CFString, CFRange(location: 0, length: piece.length)) as NSFont
                // No font here has it: the text system's to draw.
                guard substitute.fontName != "LastResort", substitute.fontName != ".LastResort" else { return }
                changes.append((piece, unique(substitute)))
            }
            for index in 0..<run.length {
                if unseen[index] { continue }
                let missing = glyphs[index] == 0 && characters[index] > 32 && characters[index] != 0xFFFC
                if missing { if start == nil { start = index } } else { close(index) }
            }
            close(run.length)
        }
        for (piece, font) in changes { text.addAttribute(.font, value: font, range: piece) }
    }
}
#endif
