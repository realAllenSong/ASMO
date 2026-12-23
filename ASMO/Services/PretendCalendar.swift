#if DEBUG
import Foundation

/// Debug test runs never touch the person's Calendar (EventKitGate). ASMO_TEST_EVENTS stands in for it, so what a new
/// Mac shows can be seen: "on" (allowed already), "ask" (allowed when the welcome asks), "deny" (refused).
@MainActor
final class PretendCalendar {
    nonisolated static let mode = ProcessInfo.processInfo.environment["ASMO_TEST_EVENTS"]
    nonisolated static var on: Bool { mode != nil }
    static let shared: PretendCalendar? = on ? PretendCalendar() : nil

    var events = mode == "on"
    var reminders = mode == "on"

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

    nonisolated static func made(from: Date, to: Date, calendar: Calendar, important: Set<String>) -> [SystemEvent] {
        let today = calendar.startOfDay(for: .now)
        return plan.compactMap { offset, minute, length, title, source in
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
