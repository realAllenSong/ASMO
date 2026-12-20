import Foundation
import Testing
@testable import ASMOCore

/// How lines of the day page are read (the parts of the page editor that don't need AppKit).
struct PageLinesTests {
    private var clock: CaptureClock {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return CaptureClock(now: calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 22, minute: 30))!, calendar: calendar)
    }

    // Finding 18, second audit #14: a line ending in a colon, a bare link, a numbered line are items in their words.
    @Test func linesAreItemsInTheirWordsAndOnlyQuotesAndHeadingsStayNotes() {
        #expect(!NoteRule.looksLikeNote("Research:", heading: false))
        #expect(!NoteRule.looksLikeNote("Release:", heading: false))
        #expect(!NoteRule.looksLikeNote("准备材料：", heading: false))
        #expect(!NoteRule.looksLikeNote("https://example.com", heading: false))
        #expect(NoteRule.looksLikeNote("> context", heading: false))
        #expect(NoteRule.looksLikeNote("### Heading", heading: false))
        #expect(NoteRule.looksLikeNote("Anything", heading: true))
        #expect(NoteRule.stripMarker("A. Research") == "A. Research")
        #expect(NoteRule.stripMarker("1) foo") == "1) foo")
        #expect(NoteRule.stripMarker("•  1. foo") == "1. foo")
        #expect(NoteRule.stripMarker("https://example.com") == "https://example.com")
    }

    // Finding 22: a picture's Markdown left as text (it didn't load) is not saved as a task; a line that only
    // mentions one is.
    @Test func aPicturesMarkdownLeftAsTextIsANote() {
        #expect(NoteRule.looksLikeNote("![Photo](https://example.com/p.png)", heading: false))
        #expect(NoteRule.looksLikeNote("![](~/Desktop/a.png)", heading: false))
        #expect(!NoteRule.looksLikeNote("Send ![Photo](https://example.com/p.png) to Li", heading: false))
        #expect(!NoteRule.looksLikeNote("[Docs](https://example.com)", heading: false))
    }

    // Finding 19: a checked box saves the item done.
    @Test func aCheckedBoxIsDoneAndItsMarkIsNotPartOfTheTitle() {
        #expect(NoteRule.isChecked("☑ Pay rent"))
        #expect(NoteRule.isChecked("[x] Pay rent"))
        #expect(NoteRule.isChecked("- [X] Pay rent"))
        #expect(NoteRule.isChecked("\t☑ Pay rent"))
        #expect(!NoteRule.isChecked("☐ Pay rent"))
        #expect(!NoteRule.isChecked("[ ] Pay rent"))
        #expect(!NoteRule.isChecked("Pay rent [x] "))
        #expect(!NoteRule.isChecked("• Pay rent"))
        #expect(NoteRule.stripMarker("☑ Pay rent") == "Pay rent")
        #expect(NoteRule.stripMarker("[x] Pay rent") == "Pay rent")
        #expect(NoteRule.stripMarker("- [ ] Pay rent") == "Pay rent")
    }

    // Finding 15: any depth; spaces in a pasted outline count as levels; bullets repeat below the fourth level.
    @Test func depthComesFromTabsOrPairsOfSpacesAtAnyLevel() {
        #expect(PageIndent.depth(of: "Parent") == 0)
        #expect(PageIndent.depth(of: "  Child") == 1)
        #expect(PageIndent.depth(of: "    Grandchild") == 2)
        #expect(PageIndent.depth(of: "\t\tTwo") == 2)
        #expect(PageIndent.depth(of: "\t  Two") == 2)
        #expect(PageIndent.depth(of: String(repeating: "\t", count: 8) + "• deep") == 8)
        #expect(PageIndent.depth(of: " one space") == 0)
        #expect(PageIndent.indentLength(of: "\t  x") == 3)
        #expect(PageIndent.maxDepth >= 8)
        #expect((0..<9).map(PageIndent.bullet) == ["•", "◦", "▪", "‣", "•", "◦", "▪", "‣", "•"])
        // Eight levels deep: each line hangs from the one above it.
        let lines = (0..<9).map { PageLineShape(depth: $0, isItem: true) }
        #expect(lines.indices.map { PageParents.parent(of: $0, in: lines) } == [nil, 0, 1, 2, 3, 4, 5, 6, 7])
    }

    @Test func pastedSpaceIndentedLinesNestUnderTheLineAbove() {
        let raw = ["Parent", "  Child", "    Grandchild", "  Second child", "Next"]
        let lines = raw.map { PageLineShape(depth: PageIndent.depth(of: $0), isItem: true) }
        #expect(lines.indices.map { PageParents.parent(of: $0, in: lines) } == [nil, 0, 1, 0, nil])
    }

    // Finding 3: a line split before its words keeps the item on the line with the words.
    @Test func theLineWithWordsIsTheItemWhenTwoLinesCarryItsMarks() {
        #expect(PageIdentity.claimant(["", "Title"]) == 1)
        #expect(PageIdentity.claimant(["Title", "Title copy"]) == 0)
        #expect(PageIdentity.claimant(["", " "]) == 0)
    }

    // Finding 2: replacing everything on an item's line keeps it that item.
    @Test func replacingAllOfALineIsARetitleNotANewItem() {
        // "• Old title\n" at 10: the content is 10..<21, the line break at 21.
        #expect(PageIdentity.replacesWholeLine(lineStart: 10, contentEnd: 21, editLocation: 10, editLength: 11, replacement: "Replacement"))
        // Only part of it, or with the line break, or emptied: not that.
        #expect(!PageIdentity.replacesWholeLine(lineStart: 10, contentEnd: 21, editLocation: 13, editLength: 8, replacement: "x"))
        #expect(!PageIdentity.replacesWholeLine(lineStart: 10, contentEnd: 21, editLocation: 10, editLength: 12, replacement: "x"))
        #expect(!PageIdentity.replacesWholeLine(lineStart: 10, contentEnd: 21, editLocation: 10, editLength: 11, replacement: ""))
        #expect(!PageIdentity.replacesWholeLine(lineStart: 10, contentEnd: 21, editLocation: 10, editLength: 11, replacement: "a\nb"))
    }

    // Second audit #12: undoing the bullet drawn in front of a typed line leaves the item, not words to make again.
    @Test func theBulletIsTheOnlyPartOfATypedLineReplacedWhenItIsDrawn() {
        // "Buy milk" drawn as "•  Buy milk": only the bullet is put in (⌘Z takes it out, the words stay the item).
        #expect(PageIdentity.sharedEnd("Buy milk\n", "•  Buy milk\n") == 9)
        #expect(PageIdentity.sharedEnd("- Buy milk", "•  Buy milk") == 9)
        #expect(PageIdentity.sharedEnd("•  买牛奶👍", "•  买牛奶👍") == ("•  买牛奶👍" as NSString).length)
        // Whole characters only: a different emoji sharing its last UTF-16 unit isn't split.
        #expect(PageIdentity.sharedEnd("a😀", "b😐") == 0)
        #expect(PageIdentity.sharedEnd("", "•  x") == 0)
    }

    // Finding 7: an item put at the end of a page whose last line has no line break starts a line of its own.
    @Test func textPutAfterALineWithoutABreakStartsANewLine() {
        #expect(PageIdentity.needsBreak(before: 6, in: "• Task"))
        #expect(!PageIdentity.needsBreak(before: 7, in: "• Task\n"))
        #expect(!PageIdentity.needsBreak(before: 0, in: "• Task"))
        #expect(PageIdentity.needsBreak(before: 5, in: "日程\nab"))
    }

    // Finding 6: a save pushes only what the page changed.
    @Test func aTitleEditPushesTheTitleAndNotTheCheckMarkOrTheDay() {
        let saved = PageLineState(text: "Draft", depth: 0, parent: nil, style: nil, struck: false, day: "2026-12-11")
        var now = saved
        now.text = "Draft v2"
        #expect(now.changes(since: saved) == [.text])
        now.struck = true
        now.depth = 1
        now.parent = "P"
        #expect(now.changes(since: saved) == [.text, .struck, .depth, .parent])
        #expect(saved.changes(since: saved).isEmpty)
        #expect(saved.changes(since: nil).count == 6)
    }

    // Finding 18: a new line and an edited one read alike; relative words count from the page's day.
    @Test func aTimeInTheMiddleOfTheWordsIsPartOfThemForNewAndEditedLines() {
        let page = PlanDate(year: 2026, month: 12, day: 20)
        let local = PageLineRead.clock(clock, page: page)
        let middle = PageLineRead.read("Call Alex 15:00 please", clock: local, day: page)
        #expect(middle.title == "Call Alex 15:00 please")
        #expect(middle.schedule == page)
        let leading = PageLineRead.read("15:00 Call Alex", clock: local, day: page)
        #expect(leading.title == "Call Alex")
        #expect(leading.schedule.minuteOfDay == 15 * 60 && leading.schedule.dayOnly == page)
    }

    @Test func tomorrowOnAPageIsTheDayAfterThatPageNotAfterToday() {
        let page = PlanDate(year: 2026, month: 12, day: 20)
        let read = PageLineRead.read("明天 交材料", clock: PageLineRead.clock(clock, page: page), day: page)
        #expect(read.schedule.dayOnly == PlanDate(year: 2026, month: 12, day: 21))
        #expect(read.title == "交材料")
    }

    // A to-do written in Reminders reads as it would on the page: its time from the start of the words.
    @Test func aReminderTitleWithATimeRangeReadsAsOnThePage() {
        let page = PlanDate(year: 2026, month: 12, day: 20)
        let local = PageLineRead.clock(clock, page: page)
        let range = PageLineRead.read("2-3点 开会", clock: local, day: page)
        #expect(range.title == "开会")
        #expect(range.schedule.minuteOfDay == 14 * 60 && range.schedule.dayOnly == page)
        #expect(range.endMinute == 15 * 60)
        let plain = PageLineRead.read("买牛奶", clock: local, day: page)
        #expect(plain.title == "买牛奶" && plain.schedule == page)
    }

    // Finding 5: the lines under a line that moves to another day.
    @Test func theBlockUnderALineIsItsDeeperLinesUpToTheNextLineAtItsLevel() {
        typealias L = PageLineShape
        let lines = [L(depth: 0, isItem: true), L(depth: 0, isItem: true), L(depth: 1, isItem: true), L(depth: 2, isItem: true),
                     L(depth: 0, isItem: false, isBlank: true), L(depth: 1, isItem: true), L(depth: 0, isItem: true),
                     L(depth: 1, isItem: true), L(depth: 0, isItem: false, isBlank: true)]
        #expect(PageParents.block(of: 1, in: lines) == 2..<6)
        #expect(PageParents.block(of: 0, in: lines) == 1..<1)
        #expect(PageParents.block(of: 6, in: lines) == 7..<8)
        #expect(PageParents.block(of: 3, in: lines) == 4..<4)
    }

    // Finding 17: writing between items goes with the item above it when the items are put in order.
    @Test func notesBetweenItemsTravelWithTheItemAboveThem() {
        // intro, A, > about A, B, [picture], 9:00 C (timed, goes first), blank writing line.
        let ids: [String?] = [nil, "A", nil, "B", nil, "C", nil]
        let blank = [false, false, false, false, false, false, true]
        #expect(PageSegments.order(ids: ids, blank: blank, wanted: ["C", "A", "B"]) == [0, 5, 1, 2, 3, 4, 6])
        #expect(PageSegments.order(ids: ids, blank: blank, wanted: ["A", "B", "C"]) == [0, 1, 2, 3, 4, 5, 6])
        #expect(PageSegments.order(ids: ids, blank: blank, wanted: ["A", "B"]) == nil)
    }

    @Test func savedNotesAreDrawnUnderTheItemTheyWereWrittenUnder() {
        typealias S = PageSegments.Slot
        // Notes: 0 above everything, 1 under A, 2 under B, 3 under an item gone since, 4 with no anchor saved.
        let slots = PageSegments.place(lines: ["A", "B", "C"], notes: 5, anchors: ["", "A", "B", "gone"])
        #expect(slots == [S.note(0), .line(0), .note(1), .line(1), .note(2), .line(2), .note(3), .note(4)])
        // Pages saved before anchors existed: notes after the items, as before.
        #expect(PageSegments.place(lines: ["A"], notes: 2, anchors: nil) == [S.line(0), .note(0), .note(1)])
    }

    // Finding 20: carry-over is by item, not by words, and an item takes what hangs under it.
    @Test func twoItemsWithTheSameWordsBothMoveAndChildrenComeAlong() {
        let yesterday = PlanDate(year: 2026, month: 12, day: 10), today = PlanDate(year: 2026, month: 12, day: 11)
        let floor = PlanDate(year: 2026, month: 11, day: 11)
        let p1 = UUID(), p2 = UUID(), e1 = UUID(), e2 = UUID(), timed = UUID(), done = UUID(), old = UUID()
        let items = [
            CarryCandidate(id: p1, parent: nil, day: yesterday, timed: false, done: false),
            CarryCandidate(id: e1, parent: p1, day: yesterday, timed: false, done: false),
            CarryCandidate(id: timed, parent: p1, day: PlanDate(year: 2026, month: 12, day: 10, hour: 15, minute: 0), timed: true, done: false),
            CarryCandidate(id: done, parent: p1, day: yesterday, timed: false, done: true),
            CarryCandidate(id: p2, parent: nil, day: yesterday, timed: false, done: false),
            CarryCandidate(id: e2, parent: p2, day: yesterday, timed: false, done: false),
            CarryCandidate(id: old, parent: nil, day: PlanDate(year: 2026, month: 10, day: 1), timed: false, done: false),
        ]
        let plan = CarryOver.plan(items, today: today, floor: floor)
        #expect(Set(plan.map(\.id)) == [p1, e1, timed, done, p2, e2])
        #expect(plan.count == 6)
        #expect(plan.first { $0.id == timed }?.along == true)
        #expect(plan.first { $0.id == p1 }?.along == false)
    }

    // Finding 13: a copy deleted in Reminders doesn't delete an item changed here while the pass was reading.
    @Test func anItemChangedDuringAMirrorPassIsNotDeletedOrOverwritten() {
        let changed = UUID(), same = UUID(), gone = UUID()
        let old = MirrorItem(kind: .reminder, title: "Old", year: 2026, month: 12, day: 11)
        var renamed = old
        renamed.title = "Renamed"
        let actions: [MirrorAction] = [.deleteHere(changed, identifier: "a"), .deleteHere(same, identifier: "b"),
                                       .pull(gone, old), .create(UUID(), old)]
        let kept = MirrorPlan.dropStale(actions, planned: [changed: old, same: old, gone: old], live: [changed: renamed, same: old])
        #expect(kept.count == 2)
        #expect(kept.contains(.deleteHere(same, identifier: "b")))
    }

    // Finding 21: the agent's day keeps written order for children; only top-level timed items go first.
    @Test func timedChildrenStayWhereWrittenAndOnlyTopLevelTimedItemsGoFirst() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let plan = UUID(), draft = UUID(), call = UUID(), meeting = UUID(), later = UUID()
        let items = [DayOrderItem(id: plan, parent: nil, timed: false, createdAt: base),
                     DayOrderItem(id: draft, parent: plan, timed: false, createdAt: base.addingTimeInterval(1)),
                     DayOrderItem(id: call, parent: plan, timed: true, createdAt: base.addingTimeInterval(2)),
                     DayOrderItem(id: later, parent: nil, timed: false, createdAt: base.addingTimeInterval(3)),
                     DayOrderItem(id: meeting, parent: nil, timed: true, createdAt: base.addingTimeInterval(4))]
        let outline = DayOrder.outline(items, minutes: [call: 15 * 60, meeting: 9 * 60])
        #expect(outline.map(\.id) == [meeting, plan, draft, call, later])
        #expect(outline.map(\.depth) == [0, 0, 1, 1, 0])
    }

    @Test func anOutlineGoesAsDeepAsItIsWritten() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        var items: [DayOrderItem] = []
        var parent: UUID?
        for level in 0..<9 {
            let id = UUID()
            items.append(DayOrderItem(id: id, parent: parent, timed: false, createdAt: base.addingTimeInterval(Double(level))))
            parent = id
        }
        #expect(DayOrder.outline(items, minutes: [:]).map(\.depth) == Array(0..<9))
    }

    // Third audit: an item whose whole title is a mark keeps it; a bare bullet is still an empty line.
    @Test func aTitleThatIsOnlyAMarkIsKept() {
        #expect(NoteRule.stripMarker("•  -") == "-")
        #expect(NoteRule.stripMarker("•  ☑") == "☑")
        #expect(NoteRule.stripMarker("◦  *") == "*")
        #expect(NoteRule.stripMarker("•") == "")
        #expect(NoteRule.stripMarker("•  • 跟Li聊天") == "跟Li聊天")
    }

    // Third audit: a backup keeps where the page's writing stands among the items; an older backup still reads.
    @Test func aBackupPageKeepsItsAnchorsAndOldOnesStillRead() throws {
        let page = PlannerSnapshot.Page(dayKey: "2026-12-12", updatedAt: Date(timeIntervalSince1970: 0), pendingRaw: nil,
                                        hasFile: true, anchorsRaw: "a\nb")
        let back = try JSONDecoder().decode(PlannerSnapshot.Page.self, from: JSONEncoder().encode(page))
        #expect(back.anchorsRaw == "a\nb")
        let old = #"{"dayKey":"2026-12-12","updatedAt":0,"hasFile":true}"#.data(using: .utf8)!
        #expect(try JSONDecoder().decode(PlannerSnapshot.Page.self, from: old).anchorsRaw == nil)
    }
}
