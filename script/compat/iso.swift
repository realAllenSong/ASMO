import AppKit
// how TextKit 1 fixes and draws invisible characters after a ✦ or in a title
for s in ["✦ \u{2068}小明\u{2069}的生日", "✦ \u{2068}Allen\u{2069}’s 25th Birthday", "✦\u{FE0E} x", "✦ a\u{200F}b", "✦ 小明\u{200D}"] {
  let st = NSTextStorage(string: s, attributes: [.font: NSFont.systemFont(ofSize: 15)])
  let lm = NSLayoutManager(); st.addLayoutManager(lm); let c = NSTextContainer(size: NSSize(width: 900, height: 100)); lm.addTextContainer(c); lm.ensureLayout(for: c)
  print("==", s.unicodeScalars.map{String($0.value,radix:16)}.joined(separator:" "))
  for i in 0..<st.length { let g = lm.glyphIndexForCharacter(at: i); let f = st.attribute(.font, at: i, effectiveRange: nil) as! NSFont
    let id = lm.cgGlyph(at: g); print(String((s as NSString).character(at:i), radix:16), f.fontName, id, CTFontCopyNameForGlyph(f as CTFont, id) as String? ?? "?", lm.propertyForGlyph(at: g).rawValue, lm.location(forGlyphAt: g).x) }
}
