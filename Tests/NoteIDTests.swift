import Testing
@testable import ASMOCore

struct NoteIDTests {
    @Test func readsTheIDFromTheFrontMatterOnly() {
        #expect(NoteID.id(in: "---\ntags: a\nid: abc123\n---\nbody") == "abc123")
        #expect(NoteID.id(in: "---\nid: \"q1\"\n---\n") == "q1")
        #expect(NoteID.id(in: "# Title\nid: nope") == nil)
        #expect(NoteID.id(in: "---\ntags: a\n---\nid: nope") == nil)
    }

    @Test func addsToTheFrontMatterOrMakesOne() {
        #expect(NoteID.adding("x1", to: "# T\nbody") == "---\nid: x1\n---\n# T\nbody")
        #expect(NoteID.adding("x1", to: "---\ntags: a\n---\nbody") == "---\nid: x1\ntags: a\n---\nbody")
        // A lone rule at the top isn't front matter.
        #expect(NoteID.adding("x1", to: "---\nbody") == "---\nid: x1\n---\n---\nbody")
        #expect(NoteID.id(in: NoteID.adding("x1", to: "body")) == "x1")
    }

    @Test func newIDsAreShortAndDistinct() {
        let ids = Set((0..<200).map { _ in NoteID.make() })
        #expect(ids.count == 200)
        #expect(ids.allSatisfy { $0.count == 10 })
    }
}
