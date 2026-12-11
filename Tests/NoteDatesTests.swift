import Foundation
import Testing
@testable import ASMOCore

struct NoteDatesTests {
    private let today = PlanDate(year: 2026, month: 12, day: 10)

    private func days(_ text: String, today: PlanDate? = nil) -> [String] {
        NoteDates.find(in: text, today: today ?? self.today).map(\.day.key)
    }

    @Test func findsTheWrittenForms() {
        #expect(days("下次整理分支的时间是12月10日。") == ["2026-12-10"])
        #expect(days("12/11 前定下字段") == ["2026-12-11"])
        #expect(days("也可以在 2026-12-15 再看一遍") == ["2026-12-15"])
        #expect(days("2027年1月3日 出发") == ["2027-01-03"])
        #expect(days("2027/2/1") == ["2027-02-01"])
        #expect(days("3月8号和12/24") == ["2027-03-08", "2026-12-24"])
    }

    @Test func rangesAreWhereTheDateIs() throws {
        let text = "时间是 12月10日。"
        let found = try #require(NoteDates.find(in: text, today: today).first)
        #expect((text as NSString).substring(with: found.range) == "12月10日")
        let iso = try #require(NoteDates.find(in: "见 2026-12-15", today: today).first)
        #expect(iso.range == NSRange(location: 2, length: 10))
    }

    @Test func leavesOtherNumbersAlone() {
        #expect(days("版本 1.2/3 不是日期") == [])
        #expect(days("https://example.com/12/10") == [])
        #expect(days("比例 13/40，时间 12:30") == [])
        #expect(days("2/30 不存在，2026-02-30 也不") == [])
        #expect(days("v12/10") == [])
        #expect(days("1/2/3") == [])
    }

    @Test func aYearlessDateIsTheNearestOne() {
        #expect(NoteDates.nearestYear(month: 1, day: 3, today: today) == 2027)
        #expect(NoteDates.nearestYear(month: 11, day: 20, today: today) == 2026)
        #expect(NoteDates.nearestYear(month: 6, day: 1, today: today) == 2027)
        #expect(NoteDates.nearestYear(month: 7, day: 1, today: today) == 2026)
        #expect(NoteDates.nearestYear(month: 12, day: 28, today: PlanDate(year: 2027, month: 1, day: 2)) == 2026)
        // 2/29 only in a leap year.
        #expect(NoteDates.nearestYear(month: 2, day: 29, today: PlanDate(year: 2027, month: 6, day: 1)) == 2028)
    }
}

struct PlannerSearchTests {
    private let today = PlanDate(year: 2026, month: 12, day: 10)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    @Test func itemsMatchWordsNearestDayFirst() {
        let items = [
            PlannerSearch.Item(day: PlanDate(year: 2026, month: 11, day: 1), title: "整理书架"),
            PlannerSearch.Item(day: PlanDate(year: 2026, month: 12, day: 12, hour: 9), title: "整理分支"),
            PlannerSearch.Item(day: PlanDate(year: 2026, month: 12, day: 8), title: "整理课堂笔记"),
            PlannerSearch.Item(day: PlanDate(year: 2026, month: 12, day: 10), title: "买咖啡豆"),
        ]
        let hits = PlannerSearch.items("整理", in: items, today: today)
        #expect(hits.map(\.title) == ["整理分支", "整理课堂笔记", "整理书架"])
        #expect(hits.first?.day == PlanDate(year: 2026, month: 12, day: 12))
        #expect(PlannerSearch.items("COFFEE", in: [.init(day: today, title: "coffee beans")], today: today).count == 1)
        #expect(PlannerSearch.items("  ", in: items, today: today).isEmpty)
    }

    @Test func importantDatesLandOnTheirNextDay() {
        let dates = [
            PlannerSearch.Dated(title: "妈妈生日", rule: ImportantDateRule(month: 3, day: 4)),
            PlannerSearch.Dated(title: "结婚纪念日", rule: ImportantDateRule(month: 12, day: 20)),
        ]
        let birthday = PlannerSearch.dates("生日", in: dates, today: today, calendar: calendar)
        #expect(birthday == [PlannerSearch.Hit(kind: .date, day: PlanDate(year: 2027, month: 3, day: 4), title: "妈妈生日")])
        let both = PlannerSearch.dates("日", in: dates, today: today, calendar: calendar)
        #expect(both.map(\.title) == ["结婚纪念日", "妈妈生日"])
    }

    @Test func aTypedDateIsThatDay() {
        #expect(PlannerSearch.day("12/24", today: today)?.day == PlanDate(year: 2026, month: 12, day: 24))
        #expect(PlannerSearch.day("1月3日", today: today)?.day == PlanDate(year: 2027, month: 1, day: 3))
        #expect(PlannerSearch.day("12/24 聚会", today: today) == nil)
    }
}
