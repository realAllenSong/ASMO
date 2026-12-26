#if DEBUG
import Foundation

/// Debug test runs never touch the person's Calendar (EventKitGate). ASMO_TEST_EVENTS stands in for it, so what a new
/// Mac shows can be seen: "on" (allowed already), "ask" (allowed when the welcome asks), "deny" (refused).
@MainActor
final class PretendCalendar {
    nonisolated static let mode = ProcessInfo.processInfo.environment["ASMO_TEST_EVENTS"]
    nonisolated static var on: Bool { mode != nil }
    static let shared: PretendCalendar? = on ? PretendCalendar() : nil

    var events = mode == "on" || mode == "busy"
    var reminders = mode == "on" || mode == "busy"

    func ask(_ access: ReferenceWritableKeyPath<PretendCalendar, Bool>) async throws {
        if self[keyPath: access] { return }
        try await Task.sleep(for: .seconds(0.8))
        if Self.mode == "deny" { throw SystemPlannerError.permission }
        self[keyPath: access] = true
    }

    nonisolated static let calendars = [
        SystemCalendar(id: "holidays", title: "中国大陆节假日 · 其他", writable: false, suggestedImportant: true),
        SystemCalendar(id: "birthdays", title: "生日 · 其他", writable: false, suggestedImportant: true),
        SystemCalendar(id: "work", title: "工作 · iCloud", writable: true, suggestedImportant: false),
    ]

    /// (days from today, starts at, minutes, title, calendar)
    private nonisolated static let plan: [(Int, Int?, Int, String, String)] = [
        (0, nil, 0, "冬至", "holidays"), (0, 15 * 60, 60, "产品评审", "work"), (1, nil, 0, "平安夜", "holidays"),
        (2, nil, 0, "圣诞节", "holidays"), (3, nil, 0, "妈妈的生日", "birthdays"), (3, 10 * 60, 30, "牙医", "work"), (9, nil, 0, "元旦", "holidays"),
    ]

    /// "busy": what real calendars hold besides (days from today, for how many days, starts at, title, calendar): things
    /// that last days, titles with marks nobody sees, with line breaks, spaces, or nothing in them.
    private nonisolated static let busy: [(Int, Int, Int?, String, String)] = [
        (-6, 9, nil, "寒假", "work"), (-2, 5, nil, "圣诞假期", "holidays"), (-9, 40, nil, "租约", "work"), (-1, 3, 22 * 60, "夜车", "work"),
        (0, 1, nil, "\u{2068}Allen\u{2069}\u{2019}s 25th Birthday", "birthdays"), (1, 1, nil, "\u{2068}小明\u{2069}的生日", "birthdays"),
        (0, 1, 9 * 60, "会议\n第二行", "work"), (0, 1, 10 * 60, " 前后有空格 ", "work"), (1, 1, 11 * 60, "换行结尾\n", "work"),
        (0, 1, nil, "", "work"), (0, 1, 12 * 60, "• 圆点开头", "work"), (1, 1, 12 * 60, "✦ 星星开头", "work"), (0, 1, nil, "👨\u{200D}👩\u{200D}👧 家庭日 🎂", "holidays"),
        (0, 1, 13 * 60, "同名", "work"), (0, 1, 13 * 60, "同名", "work"), (1, 1, nil, "\t制表符\t中间", "work"), (2, 1, nil, "段落\u{2029}分隔", "work"),
        (0, 1, 14 * 60, String(repeating: "很长的标题", count: 24), "work"),
    ]

    nonisolated static func made(from: Date, to: Date, calendar: Calendar, important: Set<String>) -> [SystemEvent] {
        let today = calendar.startOfDay(for: .now)
        let more: [SystemEvent] = mode != "busy" ? [] : busy.enumerated().compactMap { index, item in
            guard let day = calendar.date(byAdding: .day, value: item.0, to: today),
                  let last = calendar.date(byAdding: .day, value: item.1, to: day) else { return nil }
            let start = day.addingTimeInterval(Double(item.2 ?? 0) * 60)
            let end = item.2 == nil ? last.addingTimeInterval(-1) : last.addingTimeInterval(Double(item.2! - 1380) * 60)
            guard end >= from, start < to else { return nil }
            return SystemEvent(id: "busy-\(item.3)-\(start.timeIntervalSinceReferenceDate)", asmoID: nil, title: item.3, note: "",
                               calendarID: item.4, calendarTitle: item.4, writable: false, start: start, end: end, allDay: item.2 == nil,
                               alertLead: nil, importantKind: item.2 == nil && important.contains(item.4) ? (item.4 == "birthdays" ? .birthday : .holiday) : nil)
        }
        return more + plan.compactMap { offset, minute, length, title, source in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let start = day.addingTimeInterval(Double(minute ?? 0) * 60)
            guard start >= from, start < to else { return nil }
            return SystemEvent(id: "pretend-\(title)-\(start.timeIntervalSinceReferenceDate)", asmoID: nil, title: title, note: "",
                               calendarID: source, calendarTitle: calendars.first { $0.id == source }?.title.components(separatedBy: " · ")[0] ?? "",
                               writable: false, start: start, end: start.addingTimeInterval(minute == nil ? 86_399 : Double(length) * 60),
                               allDay: minute == nil, alertLead: nil,
                               importantKind: important.contains(source) ? (source == "birthdays" ? .birthday : .holiday) : nil)
        }
    }
}
#endif
