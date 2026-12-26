import AppKit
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
            // Runs of characters this font has no glyph for (line breaks and tabs draw nothing: skipped).
            var start: Int?
            func close(_ end: Int) {
                guard let from = start else { return }
                start = nil
                let piece = NSRange(location: run.location + from, length: end - from)
                let substitute = CTFontCreateForString(font, string.substring(with: piece) as CFString, CFRange(location: 0, length: piece.length)) as NSFont
                changes.append((piece, unique(substitute)))
            }
            for index in 0..<run.length {
                let missing = glyphs[index] == 0 && characters[index] > 32 && characters[index] != 0x200B && characters[index] != 0xFFFC
                if missing { if start == nil { start = index } } else { close(index) }
            }
            close(run.length)
        }
        for (piece, font) in changes { text.addAttribute(.font, value: font, range: piece) }
    }
}
let names = ["2066":"LRI","2068":"FSI","2069":"PDI","200e":"LRM","200d":"ZWJ","fe0f":"VS16","202c":"PDF","feff":"BOM","ad":"SHY","2060":"WJ","200c":"ZWNJ"]
print(ProcessInfo.processInfo.operatingSystemVersionString)
var y: CGFloat = 0
let samples = ["✦ \u{2068}小明\u{2069}的生日", "✦ \u{2068}Allen\u{2069}’s 25th Birthday", "✦ a\u{2066}b\u{2069}c", "✦ a\u{200E}b", "✦ a\u{200D}b", "✦ a\u{FE0F}b", "✦\u{FE0E} x", "✦ a\u{202C}b\u{202A}", "✦ a\u{FEFF}b\u{2060}c", "✦ a\u{00AD}b\u{200C}", "✦ 🎂 生日", "✦ ❤️ 👨‍👩‍👧 a", "✦ a\u{2028}b", "✦ 𠮷野家", "✦ Ngày lễ ภาษาไทย עברית"]
let img = NSImage(size: NSSize(width: 520, height: CGFloat(samples.count) * 30)); img.lockFocusFlipped(true); NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 520, height: 900).fill()
for s in samples {
  for fixed in [true, false] {
    let text = NSMutableAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 15)])
    if fixed { SharedFonts.apply(to: text, in: NSRange(location: 0, length: text.length)) }
    let st = NSTextStorage(attributedString: text)
    let lm = NSLayoutManager(); st.addLayoutManager(lm); let c = NSTextContainer(size: NSSize(width: 260, height: 100)); lm.addTextContainer(c); lm.ensureLayout(for: c)
    lm.drawGlyphs(forGlyphRange: lm.glyphRange(for: c), at: NSPoint(x: fixed ? 0 : 260, y: y))
    if fixed { print(s.unicodeScalars.map{String($0.value,radix:16)}.joined(separator:" "))
      for i in 0..<st.length { let ch = String((s as NSString).character(at:i), radix:16); guard names[ch] != nil else { continue }
        let g = lm.glyphIndexForCharacter(at: i); let f = st.attribute(.font, at: i, effectiveRange: nil) as! NSFont; let id = lm.cgGlyph(at: g)
        print("   ", ch, names[ch]!, f.fontName, id, CTFontCopyNameForGlyph(f as CTFont, id) as String? ?? "hidden") } }
  }
  y += 30
}
img.unlockFocus()
try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
