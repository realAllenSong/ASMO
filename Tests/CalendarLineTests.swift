import Foundation
import Testing
@testable import ASMOCore

struct CalendarLineTests {
    private func day(_ n: Int) -> PlanDate { PlanDate(year: 2026, month: 12, day: n) }

    @Test("An event lasting days has its own line on each day") func ownLinePerDay() {
        let ids = (20...31).map { CalendarLine.id("ABC-12:3-801234567.0", begins: day(20), on: day($0)) }
        #expect(Set(ids).count == ids.count)
        #expect(ids[0] == "ABC-12:3-801234567.0")
        #expect(ids.allSatisfy { CalendarLine.event(of: $0) == "ABC-12:3-801234567.0" })
        #expect(CalendarLine.event(of: CalendarLine.id("occasion-X", begins: day(20), on: day(21))) == "occasion-X")
    }

    @Test("The time an event begins doesn't make it another day") func beginsAtATime() {
        #expect(CalendarLine.id("a", begins: PlanDate(year: 2026, month: 12, day: 20, hour: 22, minute: 5), on: day(20)) == "a")
    }

    @Test("Other lines' ids are their own") func otherIDs() {
        for id in ["9F0A|2026-12-20", "occasion-9F0A|2026-12-20", "reminder-x"] { #expect(CalendarLine.event(of: id) == id) }
    }

    @Test("A title is one line") func oneLine() {
        #expect(CalendarLine.title("会议\n第二行") == "会议 第二行")
        #expect(CalendarLine.title("换行结尾\r\n") == "换行结尾")
        #expect(CalendarLine.title("\t制表符\t中间 ") == "制表符 中间")
        #expect(CalendarLine.title("段落\u{2029}分隔\u{2028}行") == "段落 分隔 行")
        #expect(CalendarLine.title("Team  sync") == "Team  sync")
        #expect(CalendarLine.title("👨\u{200D}👩\u{200D}👧 家庭日") == "👨\u{200D}👩\u{200D}👧 家庭日")
        #expect(CalendarLine.title("\u{2068}Allen\u{2069}’s Birthday") == "\u{2068}Allen\u{2069}’s Birthday")
        for empty in ["", " \n\t", "\u{2068}\u{2069}", "\u{200B}"] { #expect(CalendarLine.title(empty) == nil) }
    }
}
