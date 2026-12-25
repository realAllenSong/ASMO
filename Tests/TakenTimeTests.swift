import Foundation
import Testing
@testable import ASMOCore

/// A time written without morning or evening, on a day that already holds things: the morning when it is free, the
/// evening when the morning is taken and the evening isn't.
struct TakenTimeTests {
    let day = PlanDate(year: 2026, month: 12, day: 27)

    func clock(day date: Int = 26, hour: Int = 10, minute: Int = 0) -> CaptureClock {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return CaptureClock(now: calendar.date(from: DateComponents(year: 2026, month: 12, day: date, hour: hour, minute: minute))!, calendar: calendar)
    }

    func read(_ text: String, taken: [(Int, Int?)] = [], clock now: CaptureClock? = nil, drawn: Bool = false) -> String {
        let read = PageLineRead.read(text, clock: PageLineRead.clock(now ?? clock(), page: day), day: day, drawnTime: drawn) { _ in
            taken.map { TakenTime(start: $0.0, end: $0.1) }
        }
        func t(_ m: Int?) -> String { m.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? "-" }
        return "\(t(read.schedule.minuteOfDay))-\(t(read.endMinute)) \(read.title)"
    }

    @Test func aTakenMorningMeansTheEvening() {
        let class930 = [(570, Optional(660))]
        #expect(read("8点到10点 看电影") == "08:00-10:00 看电影")
        for text in ["8点到10点 看电影", "8点-10点 看电影", "8-10点 看电影", "8:00-10:00 看电影", "八点到十点 看电影", "8点到10点看电影"] {
            #expect(read(text, taken: class930) == "20:00-22:00 看电影", "「\(text)」")
        }
        #expect(read("8点到10点 看电影", taken: [(480, 600)]) == "20:00-22:00 看电影")
        // Next to it isn't on it.
        #expect(read("8点到9点半 跑步", taken: class930) == "08:00-09:30 跑步")
        #expect(read("11点到12点 开会", taken: class930) == "11:00-12:00 开会")
    }

    @Test func whatSaysItsHalfOfTheDayIsAsWritten() {
        let taken = [(480, Optional(600))]
        #expect(read("早上8点到10点 看书", taken: taken) == "08:00-10:00 看书")
        #expect(read("上午8-10点 看书", taken: taken) == "08:00-10:00 看书")
        #expect(read("08:00-10:00 看书", taken: taken) == "08:00-10:00 看书")
        #expect(read("8am-10am 看书", taken: taken) == "08:00-10:00 看书")
        #expect(read("晚上8点到10点 看书", taken: taken) == "20:00-22:00 看书")
    }

    @Test func theEveningTakenTooLeavesTheMorning() {
        #expect(read("8点到10点 看书", taken: [(480, 600), (1200, 1260)]) == "08:00-10:00 看书")
        // 10–12 in the evening would end at midnight.
        #expect(read("10点到12点 看书", taken: [(600, 660)]) == "10:00-12:00 看书")
    }

    @Test func aLongBlockHoldsOtherThings() {
        let work = [(540, Optional(1080))]
        #expect(read("10点到11点 开会", taken: work) == "10:00-11:00 开会")
        #expect(read("10点 开会", taken: work) == "10:00-- 开会")
        // Longer than what it holds: it can't be inside.
        #expect(read("8点到10点 看书", taken: work) == "20:00-22:00 看书")
    }

    @Test func aMomentOnlyClashesWithWhatStartsThen() {
        #expect(read("8点 看电影", taken: [(480, 600)]) == "20:00-- 看电影")
        #expect(read("9点 吃药", taken: [(480, 600)]) == "09:00-- 吃药")
        #expect(read("8点 吃药", taken: [(480, nil)]) == "08:00-- 吃药")
        #expect(read("8点到10点 看书", taken: [(480, nil)]) == "20:00-22:00 看书")
    }

    @Test func aTimeOnALineThatShowsOneIsTheClockItShows() {
        let tonight = clock(day: 27, hour: 20)
        #expect(read("10:00–12:30 开会", clock: tonight, drawn: true) == "10:00-12:30 开会")
        #expect(read("10:00–11:30 开会", clock: tonight, drawn: true) == "10:00-11:30 开会")
        #expect(read("10:00–11:30 开会", taken: [(660, 720)], drawn: true) == "10:00-11:30 开会")
        #expect(read("晚上08:00–10:00 开会", drawn: true) == "20:00-22:00 开会")
        #expect(read("晚上09:00–09:30 开会", drawn: true) == "21:00-21:30 开会")
    }

    @Test func rangesOverNoonAndRightNow() {
        #expect(read("11点到1点 吃饭") == "11:00-13:00 吃饭")
        #expect(read("9点到5点 上班") == "09:00-17:00 上班")
        #expect(read("10点到12点 开会", clock: clock(day: 27, hour: 11)) == "10:00-12:00 开会")
        #expect(read("10点到11点 开会", clock: clock(day: 27, hour: 10, minute: 5)) == "10:00-11:00 开会")
        #expect(read("10点到11点 开会", clock: clock(day: 27, hour: 19)) == "22:00-23:00 开会")
        // Nothing is guessed when neither half fits.
        #expect(read("10点到12点 开会", clock: clock(day: 27, hour: 20)) == "--- 10点到12点 开会")
    }

    @Test func aPartOfTheDayMakesNumbersHours() {
        #expect(read("下午3-5 上课") == "15:00-17:00 上课")
        #expect(read("下午3-5上课") == "15:00-17:00 上课")
        #expect(read("晚上8到10 看电影") == "20:00-22:00 看电影")
        #expect(read("晚上八到十 看电影") == "20:00-22:00 看电影")
        #expect(read("早上9-11 备课") == "09:00-11:00 备课")
        #expect(PageLineRead.read("今晚8-10 看电影", clock: PageLineRead.clock(clock(day: 27), page: day), day: day).endMinute == 1320)
        for text in ["下午3-5个人来", "晚上2-3 小时作业", "下午3-5公里跑", "下午三五个人来", "晚上8-10.5"] {
            #expect(read(text) == "--- \(text)", "「\(text)」")
        }
    }

    @Test func twoNumbersAndChineseWordsAreHours() {
        #expect(read("3-5 上课") == "15:00-17:00 上课")
        #expect(read("9-11 备课") == "09:00-11:00 备课")
        #expect(read("11-1 吃饭") == "11:00-13:00 吃饭")
        #expect(read("2~3 跟小李聊天") == "14:00-15:00 跟小李聊天")
        for text in ["3-5 个人来", "3-5个人来", "7-11 买咖啡", "5-10 minute walk", "2-3 eggs", "3-5上课", "1-12 复习", "5-3 复盘", "2-2 平局",
                     "3-4 年级家长会", "1-2 单元复习", "13-15 开会", "3-5"] {
            #expect(read(text) == "--- \(text)", "「\(text)」")
        }
    }

    @Test func morningBeforeADrawnEveningTime() {
        #expect(read("早上20:00–22:00 看电影") == "08:00-10:00 看电影")
        #expect(read("早上 20:00 看电影") == "08:00-- 看电影")
        #expect(read("晚上08:00–10:00 看电影") == "20:00-22:00 看电影")
    }

    @Test func onlyATimeOrADayArrangesALine() {
        let now = PageLineRead.clock(clock(), page: day)
        for text in ["8点到10点 看书", "下午3-5 上课", "明天 交材料"] { #expect(PageLineRead.arranges(text, clock: now, day: day), "「\(text)」") }
        for text in ["看书", "8点到10点", "看书 8点到10点", "买3个苹果"] { #expect(!PageLineRead.arranges(text, clock: now, day: day), "「\(text)」") }
    }

    @Test func aDashBeforeWordsIsOnlyADash() {
        #expect(read("10:00 - Team call") == "10:00-- Team call")
        #expect(read("下午3点 - 开会") == "15:00-- 开会")
        #expect(read("08:00–开会", drawn: true) == "08:00-- 开会")
        #expect(read("2:00-3:00 开会") == "14:00-15:00 开会")
    }

    @Test func anotherTimeOnALineIsAnotherReading() {
        let now = PageLineRead.clock(clock(), page: day)
        func anew(_ text: String, _ was: String) -> Bool { PageLineRead.arrangesAnew(text, was: was, clock: now, day: day) }
        #expect(!anew("08:00–10:00 看电影吧", "08:00–10:00 看电影"))
        #expect(anew("看电影", "08:00–10:00 看电影"))
        #expect(anew("08:00–11:00 看电影", "08:00–10:00 看电影"))
        #expect(anew("明天 看电影", "看电影"))
        #expect(!anew("看电影吧", "看电影"))
    }

    @Test func theOtherHalfOfTheDay() {
        #expect(PlannerClockTime.otherHalf("08:00–10:00") == "20:00–22:00")
        #expect(PlannerClockTime.otherHalf("20:00–22:00") == "08:00–10:00")
        #expect(PlannerClockTime.otherHalf("09:30") == "21:30")
        #expect(PlannerClockTime.otherHalf("11:00–13:00") == nil)
        #expect(PlannerClockTime.otherHalf("看电影") == nil)
    }
}
