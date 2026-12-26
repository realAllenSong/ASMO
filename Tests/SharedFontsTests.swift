#if os(macOS)
import AppKit
import Testing
@testable import ASMOCore

/// Lines are drawn with the font the text system would choose, whatever is installed on the Mac.
struct SharedFontsTests {
    private func fonts(_ words: String) -> [(String, String)] {
        let text = NSMutableAttributedString(string: words, attributes: [.font: NSFont.systemFont(ofSize: 15)])
        SharedFonts.apply(to: text, in: NSRange(location: 0, length: text.length))
        var found: [(String, String)] = []
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            found.append(((words as NSString).substring(with: range), (value as? NSFont)?.fontName ?? ""))
        }
        return found
    }
    private let page = NSFont.systemFont(ofSize: 15).fontName

    @Test("The marks around a contact's name stay unseen") func contactNames() {
        for words in ["\u{2068}Allen\u{2069}\u{2019}s 25th Birthday", "a\u{2066}b\u{2069}c", "a\u{200E}b\u{200F}", "\u{202A}a\u{202C}", "a\u{FE0F}b", "\u{FEFF}a\u{2060}b\u{00AD}c"] {
            #expect(fonts(words).allSatisfy { $0.1 == page }, "\(fonts(words))")
        }
    }

    @Test("A Chinese name between the marks is drawn like Chinese anywhere") func chineseNames() throws {
        let plain = try #require(fonts("小明的生日").first).1
        let marked = fonts("\u{2068}小明\u{2069}的生日")
        #expect(marked.first { $0.0.contains("小明") }?.1 == plain)
        #expect(marked.allSatisfy { $0.1 == plain || $0.1 == page })
    }

    @Test("An emoji made of several is one picture") func joinedEmoji() {
        for emoji in ["👨\u{200D}👩\u{200D}👧", "❤\u{FE0F}", "👍🏽", "🏳\u{FE0F}\u{200D}🌈", "🇨🇳"] {
            let found = fonts("a" + emoji)
            #expect(found.count == 2 && found.last?.0 == emoji && found.last?.1.contains("Emoji") == true, "\(found)")
        }
    }

    @Test("Never the font of missing characters") func neverLastResort() {
        for words in ["✦ \u{2068}a\u{2069}", "\u{E123}", "a\u{0378}b", "✦ ◆ 春节 𠮷野家 ภาษา עברית"] {
            #expect(!fonts(words).contains { $0.1.contains("LastResort") }, "\(fonts(words))")
        }
    }
}
#endif
