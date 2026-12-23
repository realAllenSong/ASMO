#if os(macOS)
import AppKit
import CryptoKit
import EventKit
import SwiftData

/// Keeps 逐日's items in Apple Calendar and Reminders, both ways: items with a time are events in a calendar named
/// 逐日, items with only a day are reminders in a list named 逐日 (both on iCloud, so they reach the phone, the
/// watch and Google Calendar if that account is added to Calendar). Moving an event or checking off a reminder
/// there changes the item here. What to do is decided by MirrorPlan; this class only reads and writes EventKit.
///
/// It runs a few seconds after the store is saved (never while typing: the page saves after a pause in writing)
/// and when Calendar or Reminders change.
@MainActor
final class CalendarMirror {
    static let shared = CalendarMirror()

    private let store = EKEventStore()
    private var context: ModelContext?
    private var pending: DispatchWorkItem?
    private var running = false
    private var again = false
    /// Changes EventKit reports right after this mirror wrote are its own: not a reason to run again.
    private var quietUntil = Date.distantPast
    private var observers: [NSObjectProtocol] = []
    /// What the last run did (for `asmo mirror`).
    private(set) var summary: [String: Any] = ["state": "not run yet"]

    static let enabledKey = "appleMirror"
    var enabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }

    private var test: Bool { ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil }
    private var name: String { test ? "逐日（测试）" : "逐日" }
    private var recordsURL: URL { AppPaths.support.appendingPathComponent(test ? "apple-mirror-test.json" : "apple-mirror.json") }

    func start(_ container: ModelContainer) {
        guard context == nil else { return }
        // A test run (a copy of real data on a test store, a screenshot run, a UI test) never touches the person's
        // Calendar and Reminders: they are shared with the installed app and mirrored to the phone.
        guard EventKitGate.current else { summary = ["state": "off (test run)"]; return }
        context = container.mainContext
        // A change here goes out at once (a pass takes a fraction of a second); changes made together still share
        // one pass, since a pass under way takes the next ones with it.
        observers.append(NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let mirror = CalendarMirror.shared
                // A burst of changes (an agent writing many items) shares a pass, but never waits past a second.
                let waited = mirror.changedAt.map { Date.now.timeIntervalSince($0) } ?? 0
                if mirror.changedAt == nil { mirror.changedAt = .now }
                mirror.schedule(after: waited > 1 ? 0 : 0.3)
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated {
                let mirror = CalendarMirror.shared
                // Right after 逐日's own commit the notice is mostly its own echo; one that comes then still gets a
                // pass, just after the quiet, so a change made on the phone at that moment isn't left for the timer.
                let quiet = mirror.quietUntil.timeIntervalSinceNow
                mirror.schedule(after: quiet > 0 ? quiet + 0.5 : 1)
            }
        })
        // The Mac went to another time zone (New York to Beijing): the days are read in the new one, and the
        // yearly dates are put at the moment their day begins there.
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                NSTimeZone.resetSystemTimeZone()
                CalendarMirror.shared.schedule(after: 1)
            }
        })
        schedule(after: 3)
        // A change on the phone reaches this Mac through iCloud and is announced. Every minute 逐日 also asks the
        // accounts to fetch what's new (iCloud can sit on a change made on the phone for minutes otherwise) and
        // checks, which catches a notice that never came (the Mac asleep, the notice dropped); and again whenever
        // 逐日 comes to the front.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { CalendarMirror.shared.fetchNow() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                                                queue: .main) { _ in
            MainActor.assumeIsolated { CalendarMirror.shared.fetchNow() }
        })
    }
    private var timer: Timer?
    /// When the first change not yet written to Calendar and Reminders was saved here.
    private var changedAt: Date?
    /// How long the last change took from being saved here to being committed to Calendar and Reminders.
    private var lastLag: TimeInterval?

    /// Asks Calendar's and Reminders' accounts to fetch changes from their servers now, then runs a pass (the store's
    /// change notice brings another when something arrives).
    func fetchNow() {
        guard enabled, context != nil else { return }
        store.refreshSourcesIfNecessary()
        schedule(after: 0.5)
    }

    func schedule(after delay: TimeInterval) {
        guard enabled else { return }
        pending?.cancel()
        let work = DispatchWorkItem { Task { @MainActor in await CalendarMirror.shared.run() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// One pass: read both sides, write the differences. Returns what it did.
    @discardableResult
    func run() async -> [String: Any] {
        guard EventKitGate.current else { summary = ["state": "off (test run)"]; return summary }
        guard enabled else { summary = ["state": "off"]; return summary }
        if running { again = true; return summary }
        running = true
        defer {
            running = false
            if again { again = false; schedule(after: 0.1) }  // changes made during a pass go out right after it
        }
        let change = changedAt
        changedAt = nil
        let began = Date.now
        do {
            summary = try await pass()
            if let change, summary["committed"] as? Bool == true { lastLag = Date.now.timeIntervalSince(change) }
            summary["passMs"] = Int(Date.now.timeIntervalSince(began) * 1000)
            if let lastLag { summary["lastChangeToCommitMs"] = Int(lastLag * 1000) }
        } catch is NotYet {
            summary = ["state": "waiting for the welcome"]
        } catch {
            summary = ["state": "error", "error": error.localizedDescription, "while": stage]
        }
        return summary
    }

    // MARK: One pass

    private struct Problem: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// What the pass was doing (said with an error).
    private var stage = ""

    private func pass() async throws -> [String: Any] {
        guard let context else { throw Problem(message: "The store isn't open.") }
        stage = "asking for access"
        try await authorize()
        stage = "finding the 逐日 calendar and list"
        let calendar = try ensure(.event)
        let list = try ensure(.reminder)
        let clock = CaptureClock()
        let cal = clock.calendar
        let today = clock.today
        guard let todayDate = today.date(in: cal),
              // From today on: what's past stays where it is (nothing to keep in step there).
              let from = Optional(cal.startOfDay(for: todayDate)),
              let until = cal.date(byAdding: .day, value: 400, to: cal.startOfDay(for: todayDate)) else {
            throw Problem(message: "Couldn't work out the dates.")
        }
        func inWindow(_ item: MirrorItem) -> Bool {
            guard let date = cal.date(from: DateComponents(year: item.year, month: item.month, day: item.day)) else { return false }
            return date >= from && date < until
        }

        // Made there, in the 逐日 calendar or list (on the phone, by Siri): it becomes an item here first.
        stage = "taking in what was added in Calendar and Reminders"
        var records = loadRecords()
        let adopted = try await adopt(calendar: calendar, list: list, from: from, until: until, today: today, cal: cal,
                                      context: context, records: &records)

        // Yearly dates: one yearly event each, both ways.
        stage = "keeping birthdays and other yearly dates in step"
        let dateCounts = try syncDates(calendar: calendar, cal: cal, today: todayDate, context: context)

        // 逐日's side: top-level items with a day; their sub-items go in the notes.
        stage = "reading 逐日's items"
        func mirrored(_ task: TaskRecord, children: [UUID: [TaskRecord]]) -> MirrorItem? {
            // The example page of a new planner stays on this Mac: nothing on the phone, nothing rings.
            guard task.parentID == nil, !task.calendarLinked, let plan = task.schedule, !ExamplePage.untouched(task) else { return nil }
            let subs = (children[task.id] ?? []).sorted { DayOrder.written(($0.createdAt, $0.id), ($1.createdAt, $1.id)) }
                .map { ($0.completed ? "✓ " : "· ") + $0.title }
            let notes = ([task.note.trimmed] + subs).filter { !$0.isEmpty }.joined(separator: "\n")
            guard let item = MirrorItem.from(title: task.title, year: plan.year, month: plan.month, day: plan.day,
                                             hour: plan.hour, minute: plan.minute, endMinute: task.endMinute,
                                             done: task.completed, notes: notes), inWindow(item) else { return nil }
            return item
        }
        let tasks = try context.fetch(FetchDescriptor<TaskRecord>())
        let children = Dictionary(grouping: tasks.filter { $0.parentID != nil }) { $0.parentID! }
        var wanted: [UUID: MirrorItem] = [:]
        var byID: [UUID: TaskRecord] = [:]
        for task in tasks {
            guard let item = mirrored(task, children: children) else { continue }
            wanted[task.id] = item
            byID[task.id] = task
        }

        // Repeating items, a week of them: each day it repeats is a reminder (or an event, with a time) of its own,
        // so today's is in "Today" on the phone. Checked off there, it is done here for that day. A day skipped
        // here isn't written; yesterday's, left undone, goes (the settling below removes it).
        var routineDays: [UUID: (routine: UUID, day: String)] = [:]
        let routines = try context.fetch(FetchDescriptor<RoutineRecord>())
        if !routines.isEmpty {
            let marks = Dictionary(try context.fetch(FetchDescriptor<RoutineMark>()).map { ($0.routineID.uuidString + "|" + $0.dayKey, $0) },
                                   uniquingKeysWith: { first, _ in first })
            for offset in 0..<7 {
                guard let date = cal.date(byAdding: .day, value: offset, to: todayDate) else { continue }
                let day = PlanDate.from(date, calendar: cal)
                for routine in routines where routine.applies(to: day, calendar: cal) {
                    let mark = marks[routine.id.uuidString + "|" + day.key]
                    if mark?.skipped == true { continue }
                    guard let item = MirrorItem.from(title: routine.title, year: day.year, month: day.month, day: day.day,
                                                     hour: routine.startMinute.map { $0 / 60 }, minute: routine.startMinute.map { $0 % 60 },
                                                     endMinute: routine.endMinute, done: mark != nil, notes: routine.ruleLabel) else { continue }
                    let id = Self.occurrence(of: routine.id, on: day)
                    wanted[id] = item
                    routineDays[id] = (routine.id, day.key)
                }
            }
        }

        // Lunar dates fall on another Gregorian day every year, so they can't be one yearly event: each occurrence is
        // written ahead, one way, at the moment the day begins where it is kept, with an alert. (Gregorian dates are
        // yearly events, kept in step both ways by syncDates.)
        var oneWay = Set<UUID>()
        let dates = try context.fetch(FetchDescriptor<ImportantDateRecord>()).filter { $0.rule.system == .lunar }
        if !dates.isEmpty {
            let zones = Dictionary(grouping: dates) { $0.rule.timeZoneID ?? ImportantDateTimeZone.deviceID }
            for offset in 0..<400 {
                guard let date = cal.date(byAdding: .day, value: offset, to: todayDate) else { continue }
                let day = PlanDate.from(date, calendar: cal)
                for (zoneID, kept) in zones {
                    guard let begins = ImportantDateRule.dayBeginning(onLocal: day, zoneID: zoneID, localCalendar: cal) else { continue }
                    for record in kept where record.falls(on: begins.there, calendar: cal) && !record.title.trimmed.isEmpty {
                        let id = Self.occurrence(of: record.id, on: begins.there)
                        let elsewhere = begins.minute != 0 || begins.there != day
                        let zone = ImportantDateTimeZone.label(for: record.rule.timeZoneID)
                        let notes = elsewhere
                            ? String(localized: "\(zone) \(begins.there.month)月\(begins.there.day ?? 1)日") : ""
                        wanted[id] = MirrorItem(kind: .event, title: record.title.trimmed, year: day.year, month: day.month,
                                                day: day.day ?? 1, start: begins.minute != 0 ? begins.minute : nil,
                                                end: begins.minute != 0 ? min(begins.minute + 30, 24 * 60 - 1) : nil,
                                                notes: notes)
                        oneWay.insert(id)
                    }
                }
            }
        }

        // Apple's side: every copy that carries a 逐日 marker — all the reminders in the list, and events from two
        // months back (a to-do rolled over to today must find yesterday's reminder, not make another).
        stage = "reading Calendar and Reminders"
        var copies: [UUID: [MirrorCopy]] = [:]
        var objects: [String: EKCalendarItem] = [:]
        let back = cal.date(byAdding: .day, value: -60, to: from) ?? from
        var floated = false
        for event in store.events(matching: store.predicateForEvents(withStart: back, end: until, calendars: [calendar])) {
            guard let id = Self.marker(event), objects[event.calendarItemIdentifier] == nil else { continue }
            // Events written before items' times floated: made floating once, at the same time on the clock.
            if !oneWay.contains(id), !event.isAllDay, event.timeZone != nil {
                let (start, end) = (event.startDate, event.endDate)
                event.timeZone = nil
                event.startDate = start
                event.endDate = end
                if (try? store.save(event, span: .thisEvent, commit: false)) != nil { floated = true }
            }
            copies[id, default: []].append(MirrorCopy(item: Self.item(event, calendar: cal), identifier: event.calendarItemIdentifier))
            objects[event.calendarItemIdentifier] = event
        }
        if floated { try store.commit() }
        for reminder in await reminders(in: list) {
            guard let id = Self.marker(reminder), let item = Self.item(reminder) else { continue }
            copies[id, default: []].append(MirrorCopy(item: item, identifier: reminder.calendarItemIdentifier))
            objects[reminder.calendarItemIdentifier] = reminder
        }
        // The last weeks' days of repeating items are this planner's own too, also right after a restore.
        var known = Set(records.keys)
        for routine in routines {
            for offset in -60..<7 {
                guard let date = cal.date(byAdding: .day, value: offset, to: todayDate) else { continue }
                known.insert(Self.occurrence(of: routine.id, on: PlanDate.from(date, calendar: cal)))
            }
        }
        copies = MirrorPlan.ours(copies, wanted: wanted, known: known)
        let settled = MirrorPlan.settle(copies: copies, wanted: wanted, today: (today.year, today.month, today.day ?? 1))
        let present = settled.present
        let extras = settled.stale.compactMap { objects[$0] }
        // Already as it should be, and not written by this copy of 逐日 (just restored): known from now on.
        for (id, have) in present where records[id] == nil && wanted[id] == have.item {
            records[id] = MirrorRecord(item: have.item, identifier: have.identifier)
        }

        // Reading Reminders took a moment: an item changed here meanwhile (renamed, moved, checked, deleted) isn't
        // overwritten by Apple's copy, or deleted for it, on what it was before. It's settled on the next pass.
        let liveTasks = try context.fetch(FetchDescriptor<TaskRecord>())
        let liveChildren = Dictionary(grouping: liveTasks.filter { $0.parentID != nil }) { $0.parentID! }
        let liveByID = Dictionary(liveTasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var live = wanted
        for id in byID.keys { live[id] = liveByID[id].flatMap { mirrored($0, children: liveChildren) } }
        let actions = MirrorPlan.dropStale(MirrorPlan.actions(wanted: wanted, present: present, written: records, oneWay: oneWay,
                                                              checkOnly: Set(routineDays.keys)),
                                           planned: wanted, live: live)
        var counts = ["created": 0, "updated": 0, "removed": 0, "pulled": 0, "released": 0, "deleted": 0, "adopted": adopted,
                      "tidied": extras.count]
        var deletedAny = false
        var pulledAny = false
        for action in actions {
            stage = "writing: \(action)"
            switch action {
            case .create(let id, let item):
                let made: EKCalendarItem = item.kind == .event ? EKEvent(eventStore: store) : EKReminder(eventStore: store)
                made.calendar = item.kind == .event ? calendar : list
                made.url = URL(string: "asmo://mirror/\(id.uuidString)")
                write(item, to: made, calendar: cal, new: true, occasion: oneWay.contains(id))
                try save(made)
                records[id] = MirrorRecord(item: item, identifier: made.calendarItemIdentifier)
                counts["created", default: 0] += 1
            case .update(let id, let item, let identifier):
                guard let existing = objects[identifier] else { continue }
                write(item, to: existing, calendar: cal, new: false, occasion: oneWay.contains(id))
                try save(existing)
                records[id] = MirrorRecord(item: item, identifier: existing.calendarItemIdentifier)
                counts["updated", default: 0] += 1
            case .remove(let id, let identifier, _):
                if let existing = objects[identifier] { try remove(existing) }
                if wanted[id] == nil { records[id] = nil }
                counts["removed", default: 0] += 1
            case .pull(let id, let item):
                if let occurrence = routineDays[id] {
                    // One day of a repeating item checked (or unchecked) there: that day's mark here.
                    let routineID = occurrence.routine, dayKey = occurrence.day
                    let existing = try context.fetch(FetchDescriptor<RoutineMark>(
                        predicate: #Predicate { $0.routineID == routineID && $0.dayKey == dayKey }))
                    if item.done {
                        if existing.isEmpty { context.insert(RoutineMark(routineID: routineID, dayKey: dayKey, skipped: false)) }
                        else { existing.forEach { $0.skipped = false } }
                    } else {
                        existing.filter { !$0.skipped }.forEach { context.delete($0) }
                    }
                    records[id] = MirrorRecord(item: item, identifier: present[id]?.identifier ?? "")
                    pulledAny = true
                    counts["pulled", default: 0] += 1
                    continue
                }
                guard let task = byID[id] else { continue }
                let before = task.schedule?.dayOnly
                apply(item, to: task)
                // Moved to another day there: what hangs under it on its day goes along (each keeping its time).
                if let before, let after = task.schedule?.dayOnly, after != before {
                    var family = liveChildren[task.id] ?? []
                    var index = 0
                    while index < family.count, family.count < 500 {
                        family += liveChildren[family[index].id] ?? []
                        index += 1
                    }
                    for item in family where item.schedule?.dayOnly == before {
                        var schedule = after
                        schedule.hour = item.schedule?.hour
                        schedule.minute = item.schedule?.minute
                        item.schedule = schedule
                    }
                }
                records[id] = MirrorRecord(item: item, identifier: present[id]?.identifier ?? "")
                pulledAny = true
                counts["pulled", default: 0] += 1
            case .release(let id):
                records[id]?.released = true
                counts["released", default: 0] += 1
            case .deleteHere(let id, let identifier):
                // Only if it's really gone (not moved to another calendar or list, or far out of the window).
                if store.calendarItem(withIdentifier: identifier) != nil {
                    records[id]?.released = true
                    counts["released", default: 0] += 1
                    continue
                }
                guard let task = byID[id] else { continue }
                // Its sub-items on its own day were in the reminder's notes and go with it; one on another day was
                // never part of that reminder: it stays, as an item of its own.
                for child in liveChildren[id] ?? [] {
                    // So does one holding what the reminder never had (a note, a time): nothing of it is lost.
                    if let on = child.schedule?.dayOnly, on != task.schedule?.dayOnly { child.parentID = nil }
                    else if !child.note.trimmed.isEmpty || child.schedule?.hour != nil { child.parentID = nil }
                    else { context.delete(child) }
                }
                context.delete(task)
                records[id] = nil
                deletedAny = true
                counts["deleted", default: 0] += 1
            }
        }
        stage = "removing old copies"
        for extra in extras { try remove(extra) }
        stage = "saving"
        let wroteThere = actions.contains { action in
            switch action {
            case .create, .update, .remove: return true
            case .pull, .release, .deleteHere: return false
            }
        }
        let committed = wroteThere || !extras.isEmpty || dateCounts.values.contains { $0 > 0 }
        if wroteThere || !extras.isEmpty {
            quietUntil = .now.addingTimeInterval(3)
            try store.commit()
        }
        if pulledAny || deletedAny { try context.save() }
        saveRecords(records)
        // Where a reminder or event made without choosing a list goes on this Mac: only what goes into 逐日's own list
        // and calendar comes in here.
        let remindersGoTo: String = store.defaultCalendarForNewReminders()?.title ?? ""
        let eventsGoTo: String = store.defaultCalendarForNewEvents?.title ?? ""
        let events: Int = wanted.filter { $0.value.kind == .event && !oneWay.contains($0.key) }.count
        let reminders: Int = wanted.values.filter { $0.kind == .reminder }.count
        var result: [String: Any] = ["state": "ok", "calendar": calendar.title, "list": list.title,
                                     "items": wanted.count - oneWay.count - routineDays.count,
                                     "dates": oneWay.count, "routineDays": routineDays.count,
                                     "events": events, "reminders": reminders,
                                     "calendarAccount": Self.account(calendar), "listAccount": Self.account(list),
                                     "committed": committed]
        result["newRemindersGoTo"] = remindersGoTo
        result["newEventsGoTo"] = eventsGoTo
        for (key, value) in counts { result[key] = value }
        for (key, value) in dateCounts { result[key] = value }
        return result
    }

    /// Reminders and events put straight into the 逐日 list or calendar (no 逐日 marker yet) become items: a
    /// reminder on its due day (no day: today, and it gets today as its day there too), an event at its time.
    /// Repeating events stay Calendar's own.
    private func adopt(calendar: EKCalendar, list: EKCalendar, from: Date, until: Date, today: PlanDate, cal: Calendar,
                       context: ModelContext, records: inout [UUID: MirrorRecord]) async throws -> Int {
        var made: [(EKCalendarItem, MirrorItem)] = []
        for reminder in await reminders(in: list) where Self.marker(reminder) == nil && !reminder.isCompleted {
            if (reminder.title ?? "").trimmed.isEmpty { continue }
            if reminder.dueDateComponents == nil && reminder.startDateComponents == nil {
                let due = DateComponents(calendar: cal, year: today.year, month: today.month, day: today.day)
                reminder.startDateComponents = due
                reminder.dueDateComponents = due
            }
            guard let item = Self.item(reminder) else { continue }
            made.append((reminder, item))
        }
        let events = store.events(matching: store.predicateForEvents(withStart: from, end: until, calendars: [calendar]))
        for event in events where Self.marker(event) == nil && !event.hasRecurrenceRules && event.url?.scheme != "asmo" {
            if (event.title ?? "").trimmed.isEmpty { continue }
            made.append((event, Self.item(event, calendar: cal)))
        }
        guard !made.isEmpty else { return 0 }
        for (object, item) in made {
            let task = TaskRecord(title: item.plainTitle.trimmed, note: item.notes.trimmed,
                                  schedule: PlanDate(year: item.year, month: item.month, day: item.day))
            apply(item, to: task)
            // Written in Reminders the way it would be on the page ("2-3点 开会", "明天 交材料"): read the same way, so
            // it gets its time (and becomes an event at it on the next pass) and the words without it.
            if item.kind == .reminder, let day = task.schedule, day.hour == nil {
                let read = PageLineRead.read(task.title, clock: PageLineRead.clock(CaptureClock(), page: day), day: day)
                if !read.title.trimmed.isEmpty, read.title != task.title {
                    task.title = read.title
                    task.schedule = read.schedule
                    task.endMinute = read.endMinute
                }
            }
            context.insert(task)
            object.url = URL(string: "asmo://mirror/\(task.id.uuidString)")
            try save(object)
            records[task.id] = MirrorRecord(item: item, identifier: object.calendarItemIdentifier)
        }
        quietUntil = .now.addingTimeInterval(3)
        try store.commit()
        try context.save()
        saveRecords(records)
        return made.count
    }

    // MARK: Yearly dates, both ways

    private var datesURL: URL { AppPaths.support.appendingPathComponent(test ? "apple-mirror-dates-test.json" : "apple-mirror-dates.json") }

    private func loadWrittenDates() -> [UUID: DateMirror.Written] {
        guard let data = try? Data(contentsOf: datesURL),
              let decoded = try? JSONDecoder().decode([String: DateMirror.Written].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
    }

    private func saveWrittenDates(_ written: [UUID: DateMirror.Written]) {
        let plain = Dictionary(uniqueKeysWithValues: written.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(plain) { try? data.write(to: datesURL, options: .atomic) }
    }

    private static func dateMarker(_ item: EKCalendarItem) -> UUID? {
        guard let url = item.url, url.scheme == "asmo", url.host == "date" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    /// The zone a date begins in (a birthday kept in China begins at midnight there), nil for the device's own.
    private static func zone(of record: ImportantDateRecord, device: TimeZone) -> TimeZone? {
        guard let zone = ImportantDateTimeZone.resolve(record.rule.timeZoneID, device: device),
              zone.identifier != device.identifier else { return nil }
        return zone
    }

    /// The month and day an event falls on, in its own zone (all-day: on the clock).
    private static func face(of event: EKEvent, cal: Calendar) -> DateMirror.Face {
        var calendar = cal
        if !event.isAllDay, let zone = event.timeZone { calendar.timeZone = zone }
        let parts = calendar.dateComponents([.month, .day], from: event.startDate)
        return DateMirror.Face(title: (event.title ?? "").trimmed, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Writes a date as one yearly event: all day where the date is kept on this Mac's clock, else from midnight
    /// where it is kept (a birthday in China shows at 11:00 the day before in New York). Starts at this year's
    /// occurrence, or next year's when this year's is long gone.
    private func write(_ record: ImportantDateRecord, to event: EKEvent, cal: Calendar, today: Date, new: Bool) {
        let rule = record.rule
        event.title = record.title.trimmed
        let zone = Self.zone(of: record, device: cal.timeZone)
        var calendar = cal
        if let zone { calendar.timeZone = zone }
        let year = calendar.component(.year, from: today)
        var start = calendar.date(from: DateComponents(year: year, month: rule.month, day: rule.day))
        if let found = start, found < today.addingTimeInterval(-200 * 86_400) {
            start = calendar.date(from: DateComponents(year: year + 1, month: rule.month, day: rule.day))
        }
        guard let start else { return }
        if let zone {
            event.isAllDay = false
            event.timeZone = zone
            event.startDate = start
            event.endDate = start.addingTimeInterval(30 * 60)
        } else {
            event.timeZone = nil
            event.isAllDay = true
            event.startDate = start
            event.endDate = start
        }
        event.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)]
        if new { event.alarms = [EKAlarm(relativeOffset: zone == nil ? 9 * 3600 : 0)] }
    }

    /// Each Gregorian date in 逐日 is one yearly event in the 逐日 calendar: made when new, rewritten when changed
    /// here, taken back when its title or day was changed on the phone, deleted here when it was deleted there (and
    /// unchanged here). One the person's own Birthdays calendar (Contacts) already shows that day isn't written.
    private func syncDates(calendar: EKCalendar, cal: Calendar, today: Date, context: ModelContext) throws -> [String: Int] {
        var written = loadWrittenDates()
        var counts = ["datesWritten": 0, "datesTaken": 0, "datesDeleted": 0, "datesInContacts": 0]
        let records = try context.fetch(FetchDescriptor<ImportantDateRecord>())
            .filter { $0.rule.system == .gregorian && !$0.title.trimmed.isEmpty }
        // The events as they are (a yearly event shows within a year either side of today).
        var there: [UUID: EKEvent] = [:]
        let from = today.addingTimeInterval(-370 * 86_400), until = today.addingTimeInterval(370 * 86_400)
        for event in store.events(matching: store.predicateForEvents(withStart: from, end: until, calendars: [calendar])) {
            guard let id = Self.dateMarker(event), there[id] == nil else { continue }
            there[id] = event
        }
        // Contacts' birthdays, by month and day.
        var contacts: [String: [String]] = [:]
        let birthdays = store.calendars(for: .event).filter { $0.type == .birthday }
        if !birthdays.isEmpty {
            for event in store.events(matching: store.predicateForEvents(withStart: from, end: until, calendars: birthdays)) {
                let parts = cal.dateComponents([.month, .day], from: event.startDate)
                contacts["\(parts.month ?? 0)-\(parts.day ?? 0)", default: []].append(event.title ?? "")
            }
        }
        var changedHere = false
        var wroteThere = false
        let ids = Set(records.map(\.id))
        for record in records {
            let here = DateMirror.Face(title: record.title.trimmed, month: record.month, day: record.day)
            let mine = written[record.id]
            var event = there[record.id]
            if event == nil, let mine, let existing = store.calendarItem(withIdentifier: mine.identifier) as? EKEvent { event = existing }
            if event == nil, record.kind == .birthday,
               DateMirror.inContacts(record.title, contacts: contacts["\(record.month)-\(record.day)"] ?? []) {
                counts["datesInContacts", default: 0] += 1
                continue
            }
            let action = DateMirror.decide(here: here, written: mine, there: event.map { Self.face(of: $0, cal: cal) }, gone: event == nil)
            switch action {
            case .none:
                if let event { written[record.id] = DateMirror.Written(face: here, identifier: event.calendarItemIdentifier) }
            case .create:
                let made = EKEvent(eventStore: store)
                made.calendar = calendar
                made.url = URL(string: "asmo://date/\(record.id.uuidString)")
                write(record, to: made, cal: cal, today: today, new: true)
                try store.save(made, span: .futureEvents, commit: false)
                written[record.id] = DateMirror.Written(face: here, identifier: made.calendarItemIdentifier)
                wroteThere = true
                counts["datesWritten", default: 0] += 1
            case .update:
                guard let event else { continue }
                write(record, to: event, cal: cal, today: today, new: false)
                try store.save(event, span: .futureEvents, commit: false)
                written[record.id] = DateMirror.Written(face: here, identifier: event.calendarItemIdentifier)
                wroteThere = true
                counts["datesWritten", default: 0] += 1
            case .pull(let face):
                if !face.title.isEmpty { record.title = face.title }
                record.month = face.month
                record.day = face.day
                written[record.id] = DateMirror.Written(face: face, identifier: event?.calendarItemIdentifier ?? mine?.identifier ?? "")
                changedHere = true
                counts["datesTaken", default: 0] += 1
            case .deleteHere:
                context.delete(record)
                written[record.id] = nil
                changedHere = true
                counts["datesDeleted", default: 0] += 1
            }
        }
        // Deleted here: their events go too (the whole series). One this Mac never wrote is left alone (MirrorPlan.ours).
        for (id, event) in there where !ids.contains(id) && written[id] != nil {
            try store.remove(event, span: .futureEvents, commit: false)
            written[id] = nil
            wroteThere = true
            counts["datesWritten", default: 0] += 1
        }
        for (id, mine) in written where !ids.contains(id) && there[id] == nil {
            if let event = store.calendarItem(withIdentifier: mine.identifier) as? EKEvent {
                try store.remove(event, span: .futureEvents, commit: false)
                wroteThere = true
            }
            written[id] = nil
        }
        if wroteThere {
            quietUntil = .now.addingTimeInterval(3)
            try store.commit()
        }
        if changedHere { try context.save() }
        saveWrittenDates(written)
        return counts
    }

    /// Where a calendar or list lives ("iCloud", "On My Mac"): only an account the phone also has reaches it.
    private static func account(_ calendar: EKCalendar) -> String {
        guard let source = calendar.source else { return "?" }
        let kind: String
        switch source.sourceType {
        case .local: kind = "local, this Mac only"
        case .calDAV: kind = "CalDAV"
        case .exchange: kind = "Exchange"
        case .subscribed: kind = "subscribed"
        case .birthdays: kind = "birthdays"
        case .mobileMe: kind = "iCloud"
        @unknown default: kind = "other"
        }
        return "\(source.title) (\(kind))"
    }

    // MARK: EventKit

    /// Thrown before a new user has been through the welcome: the mirror doesn't ask for Calendar on its own, the
    /// welcome asks, saying why.
    struct NotYet: Error {}

    private func authorize() async throws {
        // Nor does it start while the welcome is open: the planner may be about to come back from a backup.
        guard Onboarding.done else { throw NotYet() }
        if EKEventStore.authorizationStatus(for: .event) != .fullAccess {
            guard try await store.requestFullAccessToEvents() else { throw Problem(message: "No access to Calendar.") }
        }
        if EKEventStore.authorizationStatus(for: .reminder) != .fullAccess {
            guard try await store.requestFullAccessToReminders() else { throw Problem(message: "No access to Reminders.") }
        }
    }

    /// The 逐日 calendar or list, made once (on iCloud when there is one, so it reaches the other devices).
    /// Where a reminder or an event made without choosing a list goes on this Mac, and whether that is 逐日's own
    /// list and calendar (made here now if they aren't yet, so the person can pick them as the defaults).
    struct Defaults: Equatable {
        var list: String, listIsOurs: Bool
        var calendar: String, calendarIsOurs: Bool
    }

    func defaults() -> Defaults? {
        guard EventKitGate.current, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess,
              EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let ours = try? (calendar: ensure(.event), list: ensure(.reminder)) else { return nil }
        // A fresh store: the long-lived one can keep an old answer after the person changed the setting.
        let fresh = EKEventStore()
        let list = fresh.defaultCalendarForNewReminders()
        let calendar = fresh.defaultCalendarForNewEvents
        return Defaults(list: list?.title ?? "", listIsOurs: list?.calendarIdentifier == ours.list.calendarIdentifier,
                        calendar: calendar?.title ?? "", calendarIsOurs: calendar?.calendarIdentifier == ours.calendar.calendarIdentifier)
    }

    private func ensure(_ type: EKEntityType) throws -> EKCalendar {
        let key = "appleMirror.\(type == .event ? "calendar" : "list").\(test ? "test" : "main")"
        if let id = UserDefaults.standard.string(forKey: key), let existing = store.calendar(withIdentifier: id) { return existing }
        if let existing = store.calendars(for: type).first(where: { $0.title == name && $0.allowsContentModifications }) {
            UserDefaults.standard.set(existing.calendarIdentifier, forKey: key)
            return existing
        }
        let made = EKCalendar(for: type, eventStore: store)
        made.title = name
        // An account that already holds this kind of list (an iCloud account may hold calendars but not reminders,
        // or the other way round), iCloud first, then wherever new items go by default.
        let fallback = type == .event ? store.defaultCalendarForNewEvents?.source : store.defaultCalendarForNewReminders()?.source
        let able = store.sources.filter { !$0.calendars(for: type).isEmpty }
        let iCloud = able.first { $0.sourceType == .calDAV && $0.title.compare("iCloud", options: .caseInsensitive) == .orderedSame }
        var candidates = [iCloud, fallback].compactMap { $0 } + able
        var seen = Set<String>()
        candidates = candidates.filter { seen.insert($0.sourceIdentifier).inserted }
        var lastError: Error = Problem(message: "No account for a \(type == .event ? "calendar" : "reminders list").")
        made.cgColor = NSColor(srgbRed: 0.55, green: 0.42, blue: 0.95, alpha: 1).cgColor
        var saved = false
        for source in candidates {
            made.source = source
            do { try store.saveCalendar(made, commit: true); saved = true; break } catch { lastError = error }
        }
        guard saved else { throw lastError }
        UserDefaults.standard.set(made.calendarIdentifier, forKey: key)
        return made
    }

    private func reminders(in list: EKCalendar) async -> [EKReminder] {
        let predicate = store.predicateForReminders(in: [list])
        return await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { continuation.resume(returning: $0 ?? []) }
        }
    }

    private func save(_ item: EKCalendarItem) throws {
        if let event = item as? EKEvent { try store.save(event, span: .thisEvent, commit: false) }
        else if let reminder = item as? EKReminder { try store.save(reminder, commit: false) }
    }

    private func remove(_ item: EKCalendarItem) throws {
        if let event = item as? EKEvent { try store.remove(event, span: .thisEvent, commit: false) }
        else if let reminder = item as? EKReminder { try store.remove(reminder, commit: false) }
    }

    /// One id for each time a yearly date comes round (the date's id and the day it falls on, mixed).
    private static func occurrence(of id: UUID, on day: PlanDate) -> UUID {
        let digest = SHA256.hash(data: Data((id.uuidString + "|" + day.key).utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private func write(_ item: MirrorItem, to target: EKCalendarItem, calendar cal: Calendar, new: Bool, occasion: Bool = false) {
        target.title = item.title
        target.notes = item.notes.isEmpty ? nil : item.notes
        if let event = target as? EKEvent {
            let day = DateComponents(year: item.year, month: item.month, day: item.day)
            let start = item.start ?? 0
            let end = item.end ?? start + 60
            // An item's time is the time on the clock wherever the Mac and the phone are (14:00 is 14:00 in New
            // York and in Beijing): a floating event. A yearly date begins at a moment in its own zone: fixed.
            event.timeZone = occasion ? cal.timeZone : nil
            event.isAllDay = item.start == nil
            event.startDate = cal.date(from: day).flatMap { cal.date(byAdding: .minute, value: start, to: $0) }
            event.endDate = cal.date(from: day).flatMap { cal.date(byAdding: .minute, value: end, to: $0) }
            // A new event alerts at its time, like one made in Calendar would by default.
            if new, item.start != nil, !item.done { event.alarms = [EKAlarm(relativeOffset: 0)] }
            // A birthday that begins with the local day: said at nine that morning.
            if new, occasion, item.start == nil { event.alarms = [EKAlarm(relativeOffset: 9 * 3600)] }
        } else if let reminder = target as? EKReminder {
            let due = DateComponents(calendar: cal, year: item.year, month: item.month, day: item.day)
            reminder.startDateComponents = due
            reminder.dueDateComponents = due
            reminder.isCompleted = item.done
        }
    }

    /// A change made in Calendar or Reminders, applied to the item: its title, day and time, and done.
    private func apply(_ item: MirrorItem, to task: TaskRecord) {
        let title = item.plainTitle.trimmed
        // The phone shows a title without its [[note]] links: the same words back keep the links.
        if !title.isEmpty, title != MirrorItem.phoneTitle(task.title) { task.title = title }
        var plan = PlanDate(year: item.year, month: item.month, day: item.day)
        if item.kind == .event, let start = item.start {
            plan.hour = start / 60
            plan.minute = start % 60
            let hourLong = item.end == start + 60
            task.endMinute = hourLong && task.endMinute == nil ? nil : item.end
        } else if item.kind == .reminder, let old = task.schedule, old.hour != nil {
            plan.hour = old.hour
            plan.minute = old.minute
        }
        task.schedule = plan
        task.completed = item.done
    }

    private static func marker(_ item: EKCalendarItem) -> UUID? {
        guard let url = item.url, url.scheme == "asmo", url.host == "mirror" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    private static func item(_ event: EKEvent, calendar cal: Calendar) -> MirrorItem {
        let start = cal.dateComponents([.year, .month, .day, .hour, .minute], from: event.startDate)
        let minutes = (start.hour ?? 0) * 60 + (start.minute ?? 0)
        var end: Int?
        if !event.isAllDay, let endDate = event.endDate {
            let dayStart = cal.startOfDay(for: event.startDate)
            end = min(Int(endDate.timeIntervalSince(dayStart) / 60), 24 * 60 - 1)
        }
        let title = event.title ?? ""
        return MirrorItem(kind: .event, title: title, year: start.year ?? 2000, month: start.month ?? 1, day: start.day ?? 1,
                          start: event.isAllDay ? nil : minutes, end: end, done: title.hasPrefix("✓ "), notes: event.notes ?? "")
    }

    private static func item(_ reminder: EKReminder) -> MirrorItem? {
        guard let due = reminder.dueDateComponents ?? reminder.startDateComponents,
              let year = due.year, let month = due.month, let day = due.day else { return nil }
        return MirrorItem(kind: .reminder, title: reminder.title ?? "", year: year, month: month, day: day,
                          done: reminder.isCompleted, notes: reminder.notes ?? "")
    }

    // MARK: What was written

    private func loadRecords() -> [UUID: MirrorRecord] {
        guard let data = try? Data(contentsOf: recordsURL),
              let decoded = try? JSONDecoder().decode([String: MirrorRecord].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
    }

    private func saveRecords(_ records: [UUID: MirrorRecord]) {
        let plain = Dictionary(uniqueKeysWithValues: records.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(plain) { try? data.write(to: recordsURL, options: .atomic) }
    }
}
#endif
