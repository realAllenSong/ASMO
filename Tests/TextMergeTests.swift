import Testing
@testable import ASMOCore

struct TextMergeTests {
    let base = "# A\n- one\n- two\n\n# B\n- three"

    @Test func changesInDifferentPlacesAreBothKept() {
        // The agent adds a summary after each section; meanwhile a line is edited in the editor.
        let mine = "# A\n- one\n- two, and more\n\n# B\n- three"
        let theirs = "# A\n- one\n- two\n\n## 整理\nsum A\n\n# B\n- three\n\n## 整理\nsum B"
        #expect(TextMerge.merge(base: base, mine: mine, theirs: theirs)
                == "# A\n- one\n- two, and more\n\n## 整理\nsum A\n\n# B\n- three\n\n## 整理\nsum B")
    }

    @Test func theSameLineChangedTwoWaysKeepsBoth() {
        let mine = "# A\n- one!\n- two\n\n# B\n- three"
        let theirs = "# A\n- one?\n- two\n\n# B\n- three"
        #expect(TextMerge.merge(base: base, mine: mine, theirs: theirs) == "# A\n- one!\n- one?\n- two\n\n# B\n- three")
    }

    @Test func oneSideUnchangedTakesTheOther() {
        let other = base + "\n- four"
        #expect(TextMerge.merge(base: base, mine: base, theirs: other) == other)
        #expect(TextMerge.merge(base: base, mine: other, theirs: base) == other)
        #expect(TextMerge.merge(base: base, mine: other, theirs: other) == other)
    }

    @Test func insertionsAtTheSamePlaceAreBothKept() {
        let mine = base + "\nmine"
        let theirs = base + "\ntheirs"
        #expect(TextMerge.merge(base: base, mine: mine, theirs: theirs) == base + "\nmine\ntheirs")
    }

    @Test func anInsertionBeforeAnEditedLineIsNotAConflict() {
        let mine = "# A\n- one\n- two\n\n# B\n- three edited"
        let theirs = "# A\n- one\n- two\n\n# B\nnew\n- three"
        #expect(TextMerge.merge(base: base, mine: mine, theirs: theirs) == "# A\n- one\n- two\n\n# B\nnew\n- three edited")
    }
}
