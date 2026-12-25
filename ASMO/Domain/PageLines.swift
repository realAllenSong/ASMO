import Foundation

/// What a line of the day page is, read from its words: its list marker, whether it is checked, whether it reads
/// as a note rather than an item.
enum NoteRule {
    private static let markers = ["• ", "◦ ", "▪ ", "‣ ", "☐ ", "☑ ", "- ", "* ", "[ ] ", "[x] ", "[X] "]
    private static let checkedMarkers: Set<String> = ["☑ ", "[x] ", "[X] "]

    static func stripMarker(_ text: String) -> String {
        // A bullet with nothing after it (the line was trimmed: "•").
        if ["•", "◦", "▪", "‣", "☐", "☑", "-", "*"].contains(text.trimmingCharacters(in: .whitespaces)) { return "" }
        for marker in markers where text.hasPrefix(marker) {
            // A second bullet typed after the one Return put there ("•  • 跟Li聊天") goes too.
            // An item whose whole title is a mark ("-", "*", "☑", an agent's) keeps it as its words.
            let rest = String(text.dropFirst(marker.count).drop { $0 == " " })
            let inner = stripMarker(rest)
            return inner.isEmpty && !rest.trimmingCharacters(in: .whitespaces).isEmpty ? rest : inner
        }
        // (A number or letter at the start, "1) foo", "A. Research", is the writer's words: it stays.)
        return text
    }

    /// The line starts with a checked box ("☑ Pay rent", "- [x] Pay rent"): a thing already done.
    static func isChecked(_ text: String) -> Bool {
        var rest = Substring(text.drop { $0 == "\t" || $0 == " " })
        while let marker = markers.first(where: { rest.hasPrefix($0) }) {
            if checkedMarkers.contains(marker) { return true }
            rest = rest.dropFirst(marker.count).drop { $0 == " " }
        }
        return rest.trimmingCharacters(in: .whitespaces) == "☑"
    }

    /// Notes stay text: headings, "> " quotes. Anything else written under a day is an item, in its words: a line
    /// ending in a colon ("Research:") and a bare link included.
    static func looksLikeNote(_ text: String, heading: Bool) -> Bool {
        if heading { return true }
        let value = text.trimmed
        if value.hasPrefix(">") || value.hasPrefix("//") || value.hasPrefix("#") || value.hasPrefix("「") { return true }
        // A picture's Markdown that couldn't be drawn (it didn't load): the picture, not a thing to do.
        return value.range(of: #"^!\[[^\]]*\]\([^)]+\)$"#, options: .regularExpression) != nil
    }
}

/// A line's level on the day page: its leading tabs, or spaces (two to a level) in an outline pasted as plain text.
enum PageIndent {
    /// How deep Tab goes.
    static let maxDepth = 12
    /// Bullets by level, repeating below the fourth.
    static let bullets = ["•", "◦", "▪", "‣"]

    static func bullet(depth: Int) -> String { bullets[max(0, depth) % bullets.count] }

    static func depth(of raw: String) -> Int {
        var levels = 0, spaces = 0
        for character in raw {
            switch character {
            case "\t": levels += 1 + spaces / 2; spaces = 0
            case " ": spaces += 1
            case "\u{3000}": spaces += 2
            default: return levels + spaces / 2
            }
        }
        return levels + spaces / 2
    }

    /// The leading tabs and spaces (UTF-16 length).
    static func indentLength(of raw: String) -> Int {
        raw.utf16.prefix { $0 == 9 || $0 == 32 || $0 == 0x3000 }.count
    }
}

/// Which line is an item when several lines carry the same item's marks (a line split before its words, a copy).
enum PageIdentity {
    /// The first of them with words on it, else the first.
    static func claimant(_ texts: [String]) -> Int { texts.firstIndex { !$0.trimmed.isEmpty } ?? 0 }

    /// How much of the end of a typed line is already as it is drawn (in UTF-16, whole characters only): that part
    /// stays and takes the item's marks, the rest is replaced.
    static func sharedEnd(_ typed: String, _ drawn: String) -> Int {
        var length = 0
        for (a, b) in zip(typed.reversed(), drawn.reversed()) {
            guard Array(a.utf16) == Array(b.utf16) else { break }
            length += a.utf16.count
        }
        return length
    }

    /// An edit that replaces all of an item line (from its start to just before its line break, where its marks
    /// are) with other words: the line is still that item, retitled, not a new one.
    static func replacesWholeLine(lineStart: Int, contentEnd: Int, editLocation: Int, editLength: Int, replacement: String) -> Bool {
        editLength > 0 && contentEnd > lineStart && editLocation == lineStart && editLocation + editLength == contentEnd
            && !replacement.isEmpty && !replacement.contains("\n") && !replacement.contains("\r")
    }

    /// Text put in at `index` of `text` starts a line of its own only after a line break (else it joins the line
    /// before it, and two items share one line).
    static func needsBreak(before index: Int, in text: String) -> Bool {
        let utf16 = text.utf16
        guard index > 0, index <= utf16.count else { return false }
        return utf16[utf16.index(utf16.startIndex, offsetBy: index - 1)] != 10
    }
}

/// An item line as last saved, field by field: a save pushes only what the page changed since, so a change made
/// elsewhere meanwhile (checked off by an agent, moved in Reminders) is not written back over.
struct PageLineState: Equatable {
    var text: String
    var depth: Int
    var parent: String?
    var style: String?
    var struck: Bool
    var day: String

    enum Field: Hashable { case text, depth, parent, style, struck, day }

    func changes(since saved: PageLineState?) -> Set<Field> {
        guard let saved else { return [.text, .depth, .parent, .style, .struck, .day] }
        var result = Set<Field>()
        if text != saved.text { result.insert(.text) }
        if depth != saved.depth { result.insert(.depth) }
        if parent != saved.parent { result.insert(.parent) }
        if style != saved.style { result.insert(.style) }
        if struck != saved.struck { result.insert(.struck) }
        if day != saved.day { result.insert(.day) }
        return result
    }
}

/// How a typed line reads as an item: "每天…" aside, a date or time counts only at its start ("明天 交材料",
/// "15:00 开会"); in the middle of the words ("Call Alex 15:00 please", "订周五的票") it is part of them. The same for
/// a new line and an edited one, and relative words count from the page's day.
enum PageLineRead {
    /// The clock as seen from a page: "明天" on 12月20日's page is the 21st.
    static func clock(_ clock: CaptureClock, page day: PlanDate) -> CaptureClock {
        var copy = clock
        copy.actualNow = clock.now
        let calendar = clock.calendar
        let time = calendar.dateComponents([.hour, .minute, .second], from: clock.now)
        if let start = day.dayOnly.date(in: calendar),
           let moved = calendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: start) {
            copy.now = moved
        }
        return copy
    }

    /// `taken`: what a day already holds (without the line itself). `drawnTime`: the line already shows a time.
    static func read(_ text: String, clock: CaptureClock, day: PlanDate, drawnTime: Bool = false,
                     taken: (PlanDate) -> [TakenTime] = { _ in [] }) -> (title: String, schedule: PlanDate, endMinute: Int?) {
        var clock = clock
        clock.drawnTime = drawnTime
        let first = reading(text, clock: clock, day: day)
        // Only a morning time can turn out to be the evening's.
        guard let hour = first.schedule.hour, (7...11).contains(hour) else { return first }
        clock.taken = taken(first.schedule.dayOnly)
        return clock.taken.isEmpty ? first : reading(text, clock: clock, day: day)
    }

    /// The line starts with a time as the page draws one ("08:00 …", "08:00–10:00 …").
    static func showsTime(_ text: String) -> Bool { text.trimmed.match(#"^\d{2}:\d{2}(?!\d)"#) != nil }

    /// Whether `text` says another time or day than `was` did: saving it moves the line.
    static func arrangesAnew(_ text: String, was: String, clock: CaptureClock, day: PlanDate) -> Bool {
        var clock = clock
        clock.drawnTime = showsTime(was)
        let (now, before) = (reading(text, clock: clock, day: day), reading(was, clock: clock, day: day))
        return now.schedule != before.schedule || now.endMinute != before.endMinute
    }

    /// Whether saving the line would change what it shows or where it stands: a time or a day at its start.
    static func arranges(_ text: String, clock: CaptureClock, day: PlanDate) -> Bool {
        let read = reading(text, clock: clock, day: day)
        return read.schedule.hour != nil || read.schedule.dayOnly != day.dayOnly
    }

    private static func reading(_ text: String, clock: CaptureClock, day: PlanDate) -> (title: String, schedule: PlanDate, endMinute: Int?) {
        let written = text.trimmed
        let draft = CaptureParser.manual(written, clock: clock, selectedDay: day)
        let leads = !draft.title.trimmed.isEmpty && draft.title != written && written.hasSuffix(draft.title)
        let sure = leads && (!draft.requiresReview || draft.action != .task)
        let schedule = sure ? (draft.schedule ?? day) : day
        return (sure ? draft.title : written, schedule, schedule.hour == nil ? nil : draft.endMinute)
    }
}

/// The outline of one day's page, by line.
extension PageParents {
    /// The lines that hang under line `index`: the following lines deeper than it, up to the next written line at
    /// its depth or above (blank lines between them included, blank lines after them not).
    static func block(of index: Int, in lines: [PageLineShape]) -> Range<Int> {
        var last = index
        var next = index + 1
        while next < lines.count {
            if !lines[next].isBlank {
                if lines[next].depth <= lines[index].depth { break }
                last = next
            }
            next += 1
        }
        return (index + 1)..<(last + 1)
    }
}

/// Writing between items (quotes, notes, pictures) stays with the item above it: when items are put in order, each
/// takes the lines under it along; what is above the first item stays at the top and blank lines at the end stay
/// at the end.
enum PageSegments {
    /// `ids`: one per line of a day's section (nil for a line that isn't an item); `blank`: lines that stay at the
    /// bottom when nothing but such lines follow them (empty lines, writing not saved yet). Returns the lines' new
    /// order (indices into the section), or nil when the items are not `wanted`.
    static func order(ids: [String?], blank: [Bool], wanted: [String]) -> [Int]? {
        let items = ids.indices.filter { ids[$0] != nil }
        guard items.map({ ids[$0]! }).sorted() == wanted.sorted(), Set(wanted).count == wanted.count else { return nil }
        guard let first = items.first else { return Array(ids.indices) }
        var tail = ids.count
        while tail > first + 1, blank[tail - 1], ids[tail - 1] == nil { tail -= 1 }
        var segments: [String: [Int]] = [:]
        for (position, start) in items.enumerated() {
            let end = position + 1 < items.count ? items[position + 1] : tail
            segments[ids[start]!] = Array(start..<end)
        }
        return Array(0..<first) + wanted.flatMap { segments[$0]! } + Array(tail..<ids.count)
    }

    /// Where each saved note line goes when the day is drawn: `anchors[j]` is the item line note line `j` was under
    /// ("" before the first item). Lines of a day (`lines`, by id) come in order; a note follows its item (and the
    /// notes already after it); a note whose item isn't on the day, or without an anchor, goes after them all.
    enum Slot: Equatable { case line(Int), note(Int) }

    static func place(lines: [String], notes: Int, anchors: [String]?) -> [Slot] {
        let anchors = anchors ?? []
        let present = Set(lines)
        var after: [String: [Int]] = [:]
        var top: [Int] = [], end: [Int] = []
        for note in 0..<notes {
            guard note < anchors.count else { end.append(note); continue }
            let anchor = anchors[note]
            if anchor.isEmpty { top.append(note) } else if present.contains(anchor) { after[anchor, default: []].append(note) } else { end.append(note) }
        }
        var result = top.map(Slot.note)
        for (index, id) in lines.enumerated() {
            result.append(.line(index))
            result += (after.removeValue(forKey: id) ?? []).map(Slot.note)
        }
        return result + end.map(Slot.note)
    }
}

/// Unfinished things from past days move to today. An item moves with what hangs under it on its day (done or
/// timed ones too), so the outline stays whole; each item moves once, whatever its words.
struct CarryCandidate: Equatable {
    var id: UUID
    var parent: UUID?
    var day: PlanDate
    var timed: Bool
    var done: Bool
    /// Not an imported, calendar-linked or reminder-pending item.
    var movable: Bool

    init(id: UUID, parent: UUID?, day: PlanDate, timed: Bool, done: Bool, movable: Bool = true) {
        self.id = id; self.parent = parent; self.day = day; self.timed = timed; self.done = done; self.movable = movable
    }
}

enum CarryOver {
    /// The items to move to today: (id, taken along under a moved item). An item taken along keeps its time.
    static func plan(_ items: [CarryCandidate], today: PlanDate, floor: PlanDate) -> [(id: UUID, along: Bool)] {
        let inWindow = items.filter { $0.movable && $0.day.day != nil && $0.day.dayOnly < today && $0.day.dayOnly >= floor }
        var children: [UUID: [CarryCandidate]] = [:]
        for item in inWindow { if let parent = item.parent { children[parent, default: []].append(item) } }
        var result: [(id: UUID, along: Bool)] = []
        var taken = Set<UUID>()
        func take(_ item: CarryCandidate, along: Bool) {
            guard taken.insert(item.id).inserted else { return }
            result.append((item.id, along))
            for child in children[item.id] ?? [] where child.day.dayOnly == item.day.dayOnly { take(child, along: true) }
        }
        for item in inWindow where !item.done && !item.timed { take(item, along: false) }
        return result
    }
}
